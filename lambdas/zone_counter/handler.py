
import os, json, boto3, time, datetime

TABLE = os.environ['TABLE_NAME']
dynamodb = boto3.resource('dynamodb')
table = dynamodb.Table(TABLE)

def main(event, context):
    # Kinesis batch
    for record in event.get('Records', []):
        payload = record.get('kinesis', {}).get('data')
        if not payload:
            continue
        data = json.loads(base64_decode(payload))
        # Expected shape: {event_id, zone_id, delta, ts}
        event_id = data['event_id']
        zone_id  = data['zone_id']
        delta    = int(data.get('delta', 0))
        now_min  = datetime.datetime.utcfromtimestamp(data.get('ts', time.time())).strftime('%Y-%m-%dT%H:%M')
        pk = f"{event_id}#{zone_id}"
        table.update_item(
            Key={'pk': pk, 'ts_minute': now_min},
            UpdateExpression="ADD current_count :d SET last_update=:t",
            ExpressionAttributeValues={":d": delta, ":t": int(time.time())}
        )
    return {"statusCode": 200}

def base64_decode(b64s):
    import base64
    return base64.b64decode(b64s).decode('utf-8')
