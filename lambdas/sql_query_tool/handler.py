
import os, json, boto3

rds = boto3.client('rds-data')
CLUSTER_ARN = os.environ['CLUSTER_ARN']
SECRET_ARN  = os.environ['SECRET_ARN']
DB_NAME     = os.environ['DB_NAME']

# Allow-listed query templates
TEMPLATES = {
  "zone_load_last_10m": """
    SELECT zone_id,
           SUM(CASE WHEN delta>0 THEN 1 ELSE 0 END) -
           SUM(CASE WHEN delta<0 THEN 1 ELSE 0 END) AS net_inflow
    FROM ticket_movements
    WHERE event_id = :event_id AND ts >= (NOW() - INTERVAL '10 minutes')
    GROUP BY zone_id
  """,
  "capacity_by_zone": """
    SELECT zone_id, capacity FROM zones WHERE event_id = :event_id
  """
}

def main(event, context):
  # Expect: { "query_name": "capacity_by_zone", "params": {"event_id":"E..."} }
  body = event if isinstance(event, dict) else {}
  qname = body.get('query_name')
  params = body.get('params', {})
  if qname not in TEMPLATES:
      return {"error": "query_name not allowed"}

  sql = TEMPLATES[qname]
  sql_params = [{"name":k, "value":{"stringValue":str(v)}} for k,v in params.items()]
  res = rds.execute_statement(
      secretArn=SECRET_ARN,
      resourceArn=CLUSTER_ARN,
      database=DB_NAME,
      sql=sql,
      parameters=sql_params
  )
  rows = [row_to_obj(r) for r in res.get('records', [])]
  return {"rows": rows}

def row_to_obj(rec):
    out = {}
    for idx, field in enumerate(rec):
        # naive positional map (for demo); use column metadata in prod
        val = list(field.values())[0]
        if isinstance(val, dict):
            val = list(val.values())[0]
        out[f"c{idx}"] = val
    return out
