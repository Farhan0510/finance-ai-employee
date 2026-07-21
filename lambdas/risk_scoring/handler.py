
import os, boto3, time
from logic import risk_score

TABLE = os.environ['TABLE_NAME']
dynamodb = boto3.resource('dynamodb')
table = dynamodb.Table(TABLE)

def main(event, context):
    # In a real impl, scan top N partitions and compute risk; here we no-op quickly.
    # You can extend to broadcast via @connections (ApiGw Mgmt API) to web clients.
    return {"ok": True, "ts": int(time.time())}
