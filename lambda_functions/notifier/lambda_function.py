import boto3
import json
import os
import urllib3
from datetime import datetime, timezone

dynamodb = boto3.resource('dynamodb')
http = urllib3.PoolManager()

TABLE_NAME = os.environ.get("TABLE_NAME", "cost-optimizer-findings")
SLACK_WEBHOOK_URL = os.environ.get("SLACK_WEBHOOK_URL")


def lambda_handler(event, context):
    table = dynamodb.Table(TABLE_NAME)

    findings = get_recent_findings(table)

    if not findings:
        message = build_no_findings_message()
    else:
        message = build_report_message(findings)

    send_to_slack(message)

    return {
        "statusCode": 200,
        "body": json.dumps({"findings_reported": len(findings)})
    }


def get_recent_findings(table):
    """Scan the table for all findings (simplified - full table scan since this is low-volume)."""
    response = table.scan()
    return response.get("Items", [])


def build_no_findings_message():
    return {
        "text": "✅ *Cost Optimizer Report*\nNo idle or wasted resources detected today. Great job keeping things clean!"
    }


def build_report_message(findings):
    total_cost = sum(float(f.get("estimated_monthly_cost", 0)) for f in findings)

    lines = [f"🔴 *Cost Optimization Report - {datetime.now(timezone.utc).strftime('%Y-%m-%d')}*", ""]

    by_type = {}
    for f in findings:
        rtype = f.get("resource_type", "UNKNOWN")
        by_type.setdefault(rtype, []).append(f)

    for rtype, items in by_type.items():
        type_cost = sum(float(i.get("estimated_monthly_cost", 0)) for i in items)
        lines.append(f"*{rtype}* ({len(items)} found) — Est. ${type_cost:.2f}/month")
        for item in items[:5]:
            lines.append(f"   • `{item['resource_id']}` — {item.get('reason', 'N/A')}")
        if len(items) > 5:
            lines.append(f"   ...and {len(items) - 5} more")
        lines.append("")

    lines.append(f"*Total potential savings: ${total_cost:.2f}/month*")

    return {"text": "\n".join(lines)}


def send_to_slack(message):
    encoded_msg = json.dumps(message).encode('utf-8')
    response = http.request(
        'POST',
        SLACK_WEBHOOK_URL,
        body=encoded_msg,
        headers={'Content-Type': 'application/json'}
    )
    print(f"Slack response status: {response.status}")
