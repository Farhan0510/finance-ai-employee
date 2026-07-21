
import json, boto3, os

bedrock = boto3.client('bedrock-agent-runtime')

def main(event, context):
    # Expect body: { "agentAliasArn": "...", "inputText": "scenario", "sessionId": "user-123" }
    body = json.loads(event.get('body') or '{}')
    agent_alias_arn = body.get('agentAliasArn') or os.environ.get('AGENT_ALIAS_ARN')
    input_text = body.get('inputText', '')
    session_id = body.get('sessionId', 'anon')

    if not agent_alias_arn:
        return {"statusCode": 400, "body": json.dumps({"error":"agentAliasArn required"})}

    resp = bedrock.invoke_agent(
        agentAliasArn=agent_alias_arn,
        sessionId=session_id,
        inputText=input_text
    )
    # streaming response would be handled chunk-wise; for simplicity we return the first chunk if present
    out = {"content": ""}
    for evt in resp.get('completion', []):
        if 'chunk' in evt:
            out['content'] += evt['chunk'].get('bytes', b'').decode('utf-8')
    return {"statusCode": 200, "body": json.dumps(out)}
