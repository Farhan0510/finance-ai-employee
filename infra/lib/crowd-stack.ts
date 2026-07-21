import * as cdk from 'aws-cdk-lib';
import { Stack, StackProps, Duration, CfnOutput, RemovalPolicy } from 'aws-cdk-lib';
import * as ec2 from 'aws-cdk-lib/aws-ec2';
import * as rds from 'aws-cdk-lib/aws-rds';
import * as sm from 'aws-cdk-lib/aws-secretsmanager';
import * as s3 from 'aws-cdk-lib/aws-s3';
import * as dynamodb from 'aws-cdk-lib/aws-dynamodb';
import * as kinesis from 'aws-cdk-lib/aws-kinesis';
import * as lambda from 'aws-cdk-lib/aws-lambda';
import * as iam from 'aws-cdk-lib/aws-iam';
import * as path from 'path';

export class CrowdStack extends Stack {
  constructor(scope: cdk.App, id: string, props?: StackProps) {
    super(scope, id, props);

    // --- VPC ---
    const vpc = new ec2.Vpc(this, 'Vpc', { maxAzs: 2 });

    // --- Secrets for DB ---
    const dbSecret = new sm.Secret(this, 'AuroraSecret', {
      generateSecretString: {
        secretStringTemplate: JSON.stringify({ username: 'postgres' }),
        generateStringKey: 'password',
        excludePunctuation: true,
      },
    });

    // --- Aurora Serverless v2 (PostgreSQL) ---
    const cluster = new rds.ServerlessCluster(this, 'AuroraCluster', {
      vpc,
      engine: rds.DatabaseClusterEngine.auroraPostgres({
        version: rds.AuroraPostgresEngineVersion.VER_15_3,
      }),
      defaultDatabaseName: 'crowddb',
      enableDataApi: true,
      credentials: rds.Credentials.fromSecret(dbSecret),
    });

    // --- Buckets ---
    const siteBucket = new s3.Bucket(this, 'StaticSiteBucket', {
      blockPublicAccess: s3.BlockPublicAccess.BLOCK_ALL,
      encryption: s3.BucketEncryption.S3_MANAGED,
      removalPolicy: RemovalPolicy.RETAIN,
      autoDeleteObjects: false,
    });

    const dataBucket = new s3.Bucket(this, 'VenueDataBucket', {
      encryption: s3.BucketEncryption.S3_MANAGED,
      removalPolicy: RemovalPolicy.RETAIN,
      autoDeleteObjects: false,
    });

    // --- DynamoDB for live zone counts ---
    const zoneTable = new dynamodb.Table(this, 'ZoneCounts', {
      partitionKey: { name: 'event_id', type: dynamodb.AttributeType.STRING },
      sortKey: { name: 'zone_id', type: dynamodb.AttributeType.STRING },
      billingMode: dynamodb.BillingMode.PAY_PER_REQUEST,
      removalPolicy: RemovalPolicy.DESTROY,
    });

    // --- Kinesis for ingest stream ---
    const stream = new kinesis.Stream(this, 'IngestStream', {
      shardCount: 1,
      streamMode: kinesis.StreamMode.PROVISIONED,
      retentionPeriod: Duration.hours(24),
    });

    // --- Lambda: zone counter (Kinesis -> DynamoDB) ---
    const zoneCounter = new lambda.Function(this, 'ZoneCounter', {
      runtime: lambda.Runtime.NODEJS_18_X,
      handler: 'handler.main',
      code: lambda.Code.fromAsset(path.join(__dirname, '..', 'lambdas', 'zone_counter')),
      timeout: Duration.seconds(30),
      environment: {
        TABLE_NAME: zoneTable.tableName,
      },
    });
    zoneTable.grantReadWriteData(zoneCounter);
    stream.grantRead(zoneCounter);

    new lambda.EventSourceMapping(this, 'ZoneCounterESM', {
      target: zoneCounter,
      eventSourceArn: stream.streamArn,
      startingPosition: lambda.StartingPosition.TRIM_HORIZON,
      batchSize: 100,
      enabled: true,
    });

    // --- Minimal IAM roles for future Bedrock Agent/KB (placeholders) ---
    const kbRole = new iam.Role(this, 'KbRole', {
      assumedBy: new iam.ServicePrincipal('bedrock.amazonaws.com'),
    });
    dataBucket.grantRead(kbRole);

    const agentRole = new iam.Role(this, 'AgentRole', {
      assumedBy: new iam.ServicePrincipal('bedrock.amazonaws.com'),
    });
    zoneTable.grantReadData(agentRole);

    // --- Outputs (use UNIQUE construct IDs to avoid collisions) ---
    new CfnOutput(this, 'CrowdAuroraClusterArn', {
      value: cluster.clusterArn,
      exportName: 'AuroraClusterArn',
    });
    new CfnOutput(this, 'CrowdAuroraSecretArn', {
      value: dbSecret.secretArn,
      exportName: 'AuroraSecretArn',
    });
    new CfnOutput(this, 'CrowdAuroraDbName', {
      value: 'crowddb',
      exportName: 'AuroraDbName',
    });

    new CfnOutput(this, 'StaticSiteBucketName', {
      value: siteBucket.bucketName,
      exportName: 'StaticSiteBucket',
    });
    new CfnOutput(this, 'VenueDataBucketName', {
      value: dataBucket.bucketName,
      exportName: 'VenueDataBucket',
    });

    new CfnOutput(this, 'KbRoleArnOutput', {
      value: kbRole.roleArn,
      exportName: 'KbRoleArn',
    });
    new CfnOutput(this, 'AgentRoleArnOutput', {
      value: agentRole.roleArn,
      exportName: 'AgentRoleArn',
    });
  }
}
