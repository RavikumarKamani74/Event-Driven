import json
import boto3
import pandas as pd
from io import StringIO

s3 = boto3.client('s3')

def lambda_handler(event, context):
    print("Event:", event)
    
    bucket = event['bucket']
    key = event['key']
    
    # Read the file from S3
    response = s3.get_object(Bucket=bucket, Key=key)
    csv_content = response['Body'].read().decode('utf-8')
    
    df = pd.read_csv(StringIO(csv_content))
    
    # Example processing: calculate total sales per region if available
    if 'region' in df.columns and 'sales' in df.columns:
        processed_df = df.groupby('region')['sales'].sum().reset_index()
    else:
        processed_df = df  # no transformation if columns missing
    
    # Write processed data back to another bucket
    csv_buffer = StringIO()
    processed_df.to_csv(csv_buffer, index=False)
    
    processed_bucket = 'event-driven-processed-data-bucket'
    processed_key = 'processed_' + key
    
    s3.put_object(
        Bucket=processed_bucket,
        Key=processed_key,
        Body=csv_buffer.getvalue()
    )
    
    print(f"✅ Processed file saved as: s3://{processed_bucket}/{processed_key}")
    
    return {
        'statusCode': 200,
        'body': json.dumps(f"Processed and saved {processed_key}")
    }
