import boto3
import json
import os
from datetime import datetime, timedelta, timezone

ec2_client = boto3.client('ec2')
cloudwatch_client = boto3.client('cloudwatch')
ce_client = boto3.client('ce')
dynamodb = boto3.resource('dynamodb')

TABLE_NAME = os.environ.get("TABLE_NAME", "cost-optimizer-findings")
CPU_THRESHOLD_PERCENT = 5.0  # instances below this avg CPU are considered "idle"
LOOKBACK_DAYS = 7


def lambda_handler(event, context):
    table = dynamodb.Table(TABLE_NAME)
    findings = []

    findings.extend(find_idle_ec2_instances())
    findings.extend(find_unattached_volumes())
    findings.extend(find_unused_elastic_ips())

    publish_metrics_to_cloudwatch(findings)

    detected_at = datetime.now(timezone.utc).isoformat()

    for finding in findings:
        finding["detected_at"] = detected_at
        table.put_item(Item=finding)

    print(f"Scan complete. {len(findings)} findings written to DynamoDB.")

    return {
        "statusCode": 200,
        "body": json.dumps({
            "findings_count": len(findings),
            "detected_at": detected_at
        })
    }


def find_idle_ec2_instances():
    """Find EC2 instances with low average CPU over the lookback period."""
    findings = []
    instances = ec2_client.describe_instances(
        Filters=[{"Name": "instance-state-name", "Values": ["running"]}]
    )

    for reservation in instances["Reservations"]:
        for instance in reservation["Instances"]:
            instance_id = instance["InstanceId"]
            instance_type = instance["InstanceType"]

            avg_cpu = get_average_cpu(instance_id)

            if avg_cpu is not None and avg_cpu < CPU_THRESHOLD_PERCENT:
                estimated_cost = estimate_ec2_monthly_cost(instance_type)
                findings.append({
                    "resource_id": instance_id,
                    "resource_type": "EC2_INSTANCE",
                    "reason": f"Average CPU {avg_cpu:.2f}% over {LOOKBACK_DAYS} days (idle)",
                    "estimated_monthly_cost": estimated_cost,
                    "instance_type": instance_type
                })

    return findings


def get_average_cpu(instance_id):
    """Query CloudWatch for average CPU utilization over the lookback period."""
    end_time = datetime.now(timezone.utc)
    start_time = end_time - timedelta(days=LOOKBACK_DAYS)

    response = cloudwatch_client.get_metric_statistics(
        Namespace="AWS/EC2",
        MetricName="CPUUtilization",
        Dimensions=[{"Name": "InstanceId", "Value": instance_id}],
        StartTime=start_time,
        EndTime=end_time,
        Period=86400,  # daily datapoints
        Statistics=["Average"]
    )

    datapoints = response.get("Datapoints", [])
    if not datapoints:
        return None

    avg = sum(dp["Average"] for dp in datapoints) / len(datapoints)
    return avg


def find_unattached_volumes():
    """Find EBS volumes not attached to any instance."""
    findings = []
    volumes = ec2_client.describe_volumes(
        Filters=[{"Name": "status", "Values": ["available"]}]
    )

    for volume in volumes["Volumes"]:
        volume_id = volume["VolumeId"]
        size_gb = volume["Size"]
        volume_type = volume["VolumeType"]

        estimated_cost = estimate_ebs_monthly_cost(size_gb, volume_type)

        findings.append({
            "resource_id": volume_id,
            "resource_type": "EBS_VOLUME",
            "reason": f"Unattached volume, {size_gb}GB ({volume_type})",
            "estimated_monthly_cost": estimated_cost,
            "size_gb": size_gb
        })

    return findings


def find_unused_elastic_ips():
    """Find Elastic IPs not associated with any running instance."""
    findings = []
    addresses = ec2_client.describe_addresses()

    for address in addresses["Addresses"]:
        if "InstanceId" not in address and "NetworkInterfaceId" not in address:
            allocation_id = address.get("AllocationId", address.get("PublicIp"))
            findings.append({
                "resource_id": allocation_id,
                "resource_type": "ELASTIC_IP",
                "reason": f"Unused Elastic IP: {address.get('PublicIp')}",
                "estimated_monthly_cost": 3.60  # AWS flat rate approx for unattached EIP
            })

    return findings


def estimate_ec2_monthly_cost(instance_type):
    """
    Rough on-demand pricing lookup (simplified for project scope).
    In production, replace with a real call to the AWS Pricing API.
    """
    pricing_table = {
        "t3.micro": 7.5, "t3.small": 15, "t3.medium": 30,
        "t3.large": 60, "t3.xlarge": 120,
        "m5.large": 70, "m5.xlarge": 140
    }
    return pricing_table.get(instance_type, 50)  # fallback estimate


def estimate_ebs_monthly_cost(size_gb, volume_type):
    """Rough gp3/gp2 pricing estimate: ~$0.08/GB/month."""
    rate_per_gb = 0.08 if volume_type in ["gp3", "gp2"] else 0.10
    return round(size_gb * rate_per_gb, 2)


def publish_metrics_to_cloudwatch(findings):
    """Publish summary metrics so Grafana can visualize trends via CloudWatch."""
    total_findings = len(findings)
    total_cost = sum(float(f.get("estimated_monthly_cost", 0)) for f in findings)

    by_type_count = {}
    by_type_cost = {}
    for f in findings:
        rtype = f["resource_type"]
        by_type_count[rtype] = by_type_count.get(rtype, 0) + 1
        by_type_cost[rtype] = by_type_cost.get(rtype, 0) + float(f.get("estimated_monthly_cost", 0))

    metric_data = [
        {"MetricName": "TotalFindings", "Value": total_findings, "Unit": "Count"},
        {"MetricName": "TotalEstimatedMonthlySavings", "Value": total_cost, "Unit": "None"}
    ]

    for rtype, count in by_type_count.items():
        metric_data.append({
            "MetricName": "FindingsByType",
            "Dimensions": [{"Name": "ResourceType", "Value": rtype}],
            "Value": count,
            "Unit": "Count"
        })
        metric_data.append({
            "MetricName": "EstimatedCostByType",
            "Dimensions": [{"Name": "ResourceType", "Value": rtype}],
            "Value": by_type_cost[rtype],
            "Unit": "None"
        })

    cloudwatch_client.put_metric_data(
        Namespace="CostOptimizer",
        MetricData=metric_data
    )
