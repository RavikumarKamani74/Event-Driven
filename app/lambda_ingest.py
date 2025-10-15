import json
import boto3

def lambda_handler(event, context):
    s3 = boto3.client('s3')
    
    # Extract bucket and file details
    record = event['Records'][0]
    bucket = record['s3']['bucket']['name']
    key = record['s3']['object']['key']
    
    print(f"✅ New file uploaded: {key} in bucket {bucket}")
    
    # Simulate simple metadata recording or downstream trigger
    message = {"bucket": bucket, "key": key}
    
    # Invoke the processing Lambda
    lambda_client = boto3.client('lambda')
    lambda_client.invoke(
        FunctionName='lambda_process',
        InvocationType='Event',  # async
        Payload=json.dumps(message)
    )
    
    return {
        'statusCode': 200,
        'body': json.dumps('Ingest Lambda executed successfully.')
    }
