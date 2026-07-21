
# AI Crowd Safety Advisor — AWS Bedrock Crowd Control System

**Built at the Great Malaysia AI Hackathon 2025 (AWS track).**

A real-time crowd safety system for large public events. Live headcounts stream in from event gates, an **Amazon Bedrock Agent** monitors zone density and answers staff questions in plain language, and every recommendation is grounded in the venue's actual SOPs and playbooks via a **Bedrock Knowledge Base (RAG)** — not just the model guessing.

![Venue map with gates](docs/venue-map.png)
*Example venue layout: gates (pink) and monitored zones (blue circles) used for live headcount tracking.*

**How it works:**
- Turnstile/check-in events stream through **Kinesis → Lambda → DynamoDB** for live per-zone headcounts
- A scheduled **risk-scoring Lambda** (EventBridge, every minute) flags zones approaching unsafe density
- Staff chat with a **Bedrock Agent** through a React web app; the agent can call two tools — one to read live zone counts (DynamoDB) and one to query historical event data (Aurora Serverless, via allow-listed SQL)
- The agent also retrieves grounded answers from a **Bedrock Knowledge Base** (Titan embeddings + OpenSearch Serverless vector store) built from venue SOPs, gate playbooks, and past incident data — this is the RAG layer that keeps its advice accurate to the actual venue, not generic
- Infrastructure is fully defined as code with **AWS CDK** (VPC, Aurora, S3, DynamoDB, Kinesis, Lambdas, API Gateway, Cognito, CloudFront)

**Status:** This was fully deployed and working during the hackathon. The AWS account used has since expired, so it isn't live-hosted right now — but all the code and infrastructure-as-code below is exactly what was deployed. See `docs/venue-map.png` above and the architecture in `infra/lib/crowd-stack.ts` for the full picture.

**Stack:** AWS Bedrock (Agents + Knowledge Bases), Aurora Serverless v2, Kinesis, DynamoDB, Lambda, API Gateway, CloudFront, Cognito, OpenSearch Serverless, AWS CDK (TypeScript), React (TypeScript)

---

## Deployment guide (as run during the hackathon)

This repo is a **minimum working skeleton** to:
- stream live headcounts into DynamoDB (via Kinesis + Lambda),
- serve a website with a live map + chat to an **Amazon Bedrock Agent**,
- allow the Agent to call **secure tools** to read **Aurora** and **live zone counts**,
- retrieve venue docs and curated SQL exports via a **Bedrock Knowledge Base** (KB).

> **Note**: Some Bedrock Agent/KB resources currently require CLI/Console setup (not fully in CDK). This README gives exact, copy-paste commands.

---

## 0) Prereqs

- AWS account with access to: Bedrock, IAM, Lambda, API Gateway, Kinesis, DynamoDB, OpenSearch Serverless, S3, CloudFront, Cognito, Location Service, Aurora Serverless v2, EventBridge, Secrets Manager, DMS, Glue.
- Node.js 18+, Python 3.11+, AWS CLI v2, CDK v2.
- Configure a profile: `aws configure --profile crowd`

```bash
# In a fresh shell
cd bedrock-crowd-control-mvp/infra
npm i
npm run build
cdk bootstrap --profile crowd
```

---

## 1) Deploy base infra (VPC, Aurora, S3, DynamoDB, Kinesis, Lambdas, API, Cognito, CloudFront)

```bash
cd infra
npm run build
cdk deploy --all --profile crowd
```

Outputs include:
- `CrowdApiUrl`: REST endpoint for chat and control.
- `CrowdWebsocketUrl`: WebSocket endpoint for live zone updates.
- `StaticSiteBucket` and `CloudFrontDomainName` for the webapp.
- `AuroraSecretArn`, `AuroraClusterArn` (Data API), and `AuroraDbName`.
- `VenueDataBucket` (for KB exports/documents).

> After deploy, upload the web app build to the S3 site bucket (step **6**).

---

## 2) Create Bedrock Knowledge Base (CLI)

Replace `<REGION>` accordingly (e.g., `ap-southeast-1`), choose **Titan Embeddings** and **OpenSearch Serverless**.

```bash
export REGION=ap-southeast-1
export PROFILE=crowd
export KB_NAME="crowd-kb"
export S3_URI="s3://REPLACE_WITH_VenueDataBucket_FROM_OUTPUT/kb/"

# 2.1 Create a vector store collection (OpenSearch Serverless)
aws opensearchserverless create-collection   --name crowd-kb-vectors --type VECTORSEARCH --profile $PROFILE --region $REGION

# Arn for later:
# arn:aws:aoss:<REGION>:<ACCOUNT>:collection/crowd-kb-vectors

# 2.2 Create a knowledge base
aws bedrock create-knowledge-base --region $REGION --profile $PROFILE --cli-input-json '{
  "name": "'"$KB_NAME"'",
  "knowledgeBaseConfiguration": {
    "type": "VECTOR",
    "vectorKnowledgeBaseConfiguration": {
      "embeddingModelArn": "arn:aws:bedrock:'"$REGION"':aws:foundation-model/amazon.titan-embed-text-v2:0",
      "embeddingModelConfiguration": {}
    }
  },
  "storageConfiguration": {
    "type": "OPENSEARCH_SERVERLESS",
    "opensearchServerlessConfiguration": {
      "collectionArn": "arn:aws:aoss:'"$REGION"':'"$(aws sts get-caller-identity --query Account --output text --profile $PROFILE)"':collection/crowd-kb-vectors",
      "vectorIndexName": "kb_vectors",
      "fieldMapping": {"vectorField": "vector", "textField": "text", "metadataField": "metadata"}
    }
  },
  "roleArn": "REPLACE_WITH_KB_ROLE_ARN_FROM_CDK_OUTPUT"
}'
```

Now attach the S3 data source (your curated exports, PDFs, CSVs, SOPs):

```bash
aws bedrock create-data-source --region $REGION --profile $PROFILE --cli-input-json '{
  "knowledgeBaseId": "REPLACE_WITH_KB_ID_FROM_PREVIOUS_COMMAND",
  "name": "crowd-kb-s3",
  "dataSourceConfiguration": {
    "type": "S3",
    "s3Configuration": { "bucketArn": "arn:aws:s3:::REPLACE_WITH_VenueDataBucket_FROM_OUTPUT", "inclusionPrefixes": ["kb/"] }
  }
}'
```

Upload any venue docs and the curated **SQL exports (Parquet/CSV)** into `s3://.../kb/` and run an ingestion:

```bash
aws bedrock start-ingestion-job   --knowledge-base-id REPLACE   --data-source-id REPLACE   --region $REGION --profile $PROFILE
```

---

## 3) Create Bedrock Agent with tools (CLI)

We’ll create two Lambda tools (already deployed by CDK):  
- `sql_query_tool` (Aurora Data API, **allow-listed** queries)  
- `get_zone_counts` (DynamoDB fetch)

```bash
export AGENT_NAME="crowd-control-advisor"
export FOUNDATION_MODEL_ARN="arn:aws:bedrock:'$REGION':aws:foundation-model/anthropic.claude-3-5-sonnet-20240620-v1:0"

aws bedrock create-agent --region $REGION --profile $PROFILE --cli-input-json '{
  "agentName": "'"$AGENT_NAME"'",
  "instruction": "You are a Crowd Control Advisor. Use tools to fetch live zone counts and Aurora data. Provide actionable steps, per-5-minute plans, and risk scores.",
  "foundationModel": "'"$FOUNDATION_MODEL_ARN"'",
  "knowledgeBases": [{"knowledgeBaseId": "REPLACE_WITH_KB_ID"}],
  "idleSessionTTLInSeconds": 1800,
  "agentResourceRoleArn": "REPLACE_WITH_AGENT_ROLE_ARN_FROM_CDK_OUTPUT"
}'
```

Then register the Lambda tools with the agent and prepare it:

```bash
# tool 1 (Aurora read)
aws bedrock create-agent-action-group --region $REGION --profile $PROFILE --cli-input-json '{
  "agentId": "REPLACE_AGENT_ID",
  "actionGroupName": "sql_query_tool",
  "description": "Run allow-listed reads on Aurora (Data API)",
  "actionGroupExecutor": {"lambda": {"lambdaArn": "REPLACE_SQL_TOOL_LAMBDA_ARN_FROM_OUTPUT"}}
}'

# tool 2 (Dynamo zone counts)
aws bedrock create-agent-action-group --region $REGION --profile $PROFILE --cli-input-json '{
  "agentId": "REPLACE_AGENT_ID",
  "actionGroupName": "get_zone_counts",
  "description": "Fetch current zone counts and aggregates",
  "actionGroupExecutor": {"lambda": {"lambdaArn": "REPLACE_COUNTS_TOOL_LAMBDA_ARN_FROM_OUTPUT"}}
}'

# Deploy agent
aws bedrock prepare-agent --agent-id REPLACE_AGENT_ID --region $REGION --profile $PROFILE
```

> Note the resulting **Agent Alias** ARN for the web app API.

---

## 4) Database Migration Service (DMS) to export SQL → S3 (for KB)

1. Create a DMS replication instance (t3.medium ok).  
2. Source endpoint = Aurora cluster; Target endpoint = S3 (Parquet).  
3. Task to export `zones`, `gates`, `event_schedule`, `historical_movements` to `s3://VenueDataBucket/kb/sql_exports/`  
4. Use **Glue Crawler** to catalog the S3 data.  
5. Re-run KB ingestion when new exports land.

---

## 5) Streaming + Live counts (Kinesis → Lambda → DynamoDB)

- The `zone-counter` Lambda (deployed by CDK) consumes `CheckInEvent` records and updates `ZoneCounts` table.
- Use the provided sample emitter to push fake events for testing:

```bash
# from repo root
python tools/emitter.py --api $CrowdApiUrl --event-id DEMO-2025-01 --rate 50
```

---

## 6) Web frontend

Build & deploy:

```bash
cd webapp
npm i
npm run build

# Upload to the S3 static site bucket (from CDK outputs)
aws s3 sync dist s3://REPLACE_StaticSiteBucket/ --delete --profile $PROFILE --region $REGION
```

In **webapp/src/config.ts**, set:
- `REST_API_URL` = `CrowdApiUrl`
- `WS_URL` = `CrowdWebsocketUrl`
- `AGENT_ALIAS_ARN` = your Bedrock agent alias ARN
- `COGNITO` values from outputs

Open the `CloudFrontDomainName` in your browser.

---

## 7) Ops: EventBridge + Risk Scoring

- The `risk-scoring` Lambda is scheduled every minute via EventBridge (already in CDK).  
- Tune weights in `lambdas/risk_scoring/logic.py`.

---

## 8) Security

- IAM least-privilege per Lambda & Agent role (CDK policies).
- Secrets in **Secrets Manager** (Aurora credentials for Data API).
- WAF enabled on CloudFront (CDK creates a basic ACL, adjust rules).

---

## 9) Local testing

- `infra/test.http` includes sample HTTP calls for the REST endpoints (use VS Code REST client or curl).
- `tools/emitter.py` simulates turnstile events.

---

## 10) Tear down

```bash
cd infra
cdk destroy --all --profile crowd
# Also delete KB, Agent, OpenSearch collection manually if needed.
```

---

## Notes

- This is a learning-safe scaffold; size and pricing depend on your traffic and chosen instance/serverless settings.
- Swap models easily by changing the foundation model ARN in the Agent config.
