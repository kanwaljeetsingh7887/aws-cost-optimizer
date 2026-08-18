import boto3
import json

ec2_client = boto3.client('ec2')

REQUIRED_TAG_KEY = "AutoManaged"
REQUIRED_TAG_VALUE = "true"


def lambda_handler(event, context):
    """
    Expects event input from Step Functions containing the findings
    that were approved for remediation, e.g.:
    { "findings": [ { "resource_id": "...", "resource_type": "EC2_INSTANCE" }, ... ] }
    """
    findings = event.get("findings", [])
    results = []

    for finding in findings:
        resource_id = finding["resource_id"]
        resource_type = finding["resource_type"]

        if not is_safe_to_manage(resource_id, resource_type):
            results.append({
                "resource_id": resource_id,
                "action": "SKIPPED",
                "reason": "Missing AutoManaged=true tag"
            })
            continue

        if resource_type == "EC2_INSTANCE":
            stop_instance(resource_id)
            results.append({"resource_id": resource_id, "action": "STOPPED"})

        elif resource_type == "EBS_VOLUME":
            delete_volume(resource_id)
            results.append({"resource_id": resource_id, "action": "DELETED"})

        elif resource_type == "ELASTIC_IP":
            release_ip(resource_id)
            results.append({"resource_id": resource_id, "action": "RELEASED"})

    print(f"Remediation complete: {json.dumps(results)}")
    return {"statusCode": 200, "results": results}


def is_safe_to_manage(resource_id, resource_type):
    """Check the resource carries the AutoManaged=true tag before touching it.
    Fails CLOSED - any uncertainty or error results in NOT remediating."""
    try:
        if resource_type in ("EC2_INSTANCE", "EBS_VOLUME"):
            response = ec2_client.describe_tags(
                Filters=[
                    {"Name": "resource-id", "Values": [resource_id]},
                    {"Name": "key", "Values": [REQUIRED_TAG_KEY]}
                ]
            )
        else:
            # Elastic IPs aren't reliably covered by the same tag-filter approach here,
            # so we default to NOT safe unless explicitly confirmed - fail closed.
            return False

        tags = response.get("Tags", [])
        for tag in tags:
            if tag["Key"] == REQUIRED_TAG_KEY and tag["Value"].lower() == REQUIRED_TAG_VALUE:
                return True
        return False

    except Exception as e:
        print(f"Error checking tags for {resource_id}: {e}")
        return False  # fail closed - if unsure, do NOT remediate


def stop_instance(instance_id):
    ec2_client.stop_instances(InstanceIds=[instance_id])


def delete_volume(volume_id):
    ec2_client.delete_volume(VolumeId=volume_id)


def release_ip(allocation_id):
    ec2_client.release_address(AllocationId=allocation_id)
