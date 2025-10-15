import boto3
import pandas as pd
from io import StringIO
from datetime import datetime

s3 = boto3.client('s3')

def lambda_handler(event, context):
    processed_bucket = 'event-driven-processed-data-bucket'
    report_bucket = 'event-driven-reports-bucket'
    
    # List processed files
    response = s3.list_objects_v2(Bucket=processed_bucket)
    if 'Contents' not in response:
        print("⚠️ No processed files found.")
        return {"status": "No processed data available."}
    
    all_data = []
    
    # Read and combine all processed CSVs
    for obj in response['Contents']:
        key = obj['Key']
        file_obj = s3.get_object(Bucket=processed_bucket, Key=key)
        csv_content = file_obj['Body'].read().decode('utf-8')
        df = pd.read_csv(StringIO(csv_content))
        all_data.append(df)
    
    if not all_data:
        print("⚠️ No data to aggregate.")
        return {"status": "No data to aggregate."}
    
    final_df = pd.concat(all_data)
    
    # Example summary: total sales
    if 'sales' in final_df.columns:
        summary = final_df['sales'].sum()
        report_df = pd.DataFrame([{"total_sales": summary}])
    else:
        report_df = pd.DataFrame([{"message": "No sales column found"}])
    
    # Write summary report
    csv_buffer = StringIO()
    report_df.to_csv(csv_buffer, index=False)
    
    date_str = datetime.utcnow().strftime("%Y-%m-%d")
    report_key = f"daily_report_{date_str}.csv"
    
    s3.put_object(
        Bucket=report_bucket,
        Key=report_key,
        Body=csv_buffer.getvalue()
    )
    
    print(f"✅ Report generated: s3://{report_bucket}/{report_key}")
    
    return {
        "status": "Report generated",
        "report_path": f"s3://{report_bucket}/{report_key}"
    }
