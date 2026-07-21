
import os, json, boto3, base64, time

STREAM = os.environ['STREAM_NAME']
kinesis = boto3.client('kinesis')

def main(event, context):
    body = json.loads(event.get('body') or '{}')
    # Expect: {event_id, zone_id, delta(+1/-1), ts?}
    if not all(k in body for k in ('event_id','zone_id','delta')):
        return {"statusCode": 400, "body": json.dumps({"error":"event_id, zone_id, delta required"})}
    body.setdefault('ts', int(time.time()))
    kinesis.put_record(StreamName=STREAM, PartitionKey=body['zone_id'], Data=json.dumps(body).encode())
    return {"statusCode": 200, "body": json.dumps({"ok": True})}
