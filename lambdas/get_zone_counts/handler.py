
import os, json, boto3

TABLE = os.environ['TABLE_NAME']
dynamodb = boto3.resource('dynamodb')
table = dynamodb.Table(TABLE)

def main(event, context):
    # Payload from Bedrock tool: { "event_id": "E...", "zones": ["Z1","Z2"]? }
    body = event if isinstance(event, dict) else {}
    event_id = body.get('event_id')
    if not event_id:
        return {"error": "event_id required"}
    # For demo: query by pk prefix via Scan (replace with GSI/Query for prod)
    resp = table.scan()
    items = [i for i in resp.get('Items', []) if i['pk'].startswith(event_id + '#')]
    # Aggregate latest per zone
    latest = {}
    for i in items:
        eid_zid = i['pk']
        count = i.get('current_count', 0)
        if eid_zid not in latest or i['ts_minute'] > latest[eid_zid]['ts_minute']:
            latest[eid_zid] = {"pk": eid_zid, "ts_minute": i['ts_minute'], "current_count": count}
    return {"zones": latest}
