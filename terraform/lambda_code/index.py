import os
import urllib.parse
import boto3

def handler(event, context):
    endpoint_url = "http://172.17.0.1:4566"

    s3 = boto3.client('s3', endpoint_url=endpoint_url, region_name='us-east-1')
    ssm = boto3.client('ssm', endpoint_url=endpoint_url, region_name='us-east-1')

    source_bucket = event['Records'][0]['s3']['bucket']['name']
    object_key = urllib.parse.unquote_plus(event['Records'][0]['s3']['object']['key'], encoding='utf-8')
    target_bucket = os.environ['TARGET_BUCKET']
    ssm_param_name = os.environ['SSM_PARAMETER_NAME']

    try:
        parameter = ssm.get_parameter(Name=ssm_param_name)
        file_prefix = parameter['Parameter']['Value']

        new_object_key = f"{file_prefix}{object_key}"
        copy_source = {'Bucket': source_bucket, 'Key': object_key}
        s3.copy_object(CopySource=copy_source, Bucket=target_bucket, Key=new_object_key)
        
        return {"status": "success"}

    except Exception as e:
        print(f"FATAL ERROR: {str(e)}")
        raise e