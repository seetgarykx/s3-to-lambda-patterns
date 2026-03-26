"""
AWS Lambda handler for S3 event notifications.

Migrated from the legacy Node.js S3-to-Lambda patterns into a unified
Python Lambda function.  The handler processes S3 PutObject events,
downloads the newly created object, logs its metadata, and copies it to
a designated destination (processed) bucket.

Environment variables
---------------------
DESTINATION_BUCKET : str
    Name of the S3 bucket where processed objects are stored.
"""

import json
import logging
import os
import urllib.parse

import boto3

logger = logging.getLogger()
logger.setLevel(logging.INFO)

s3_client = boto3.client("s3")

DESTINATION_BUCKET = os.environ.get("DESTINATION_BUCKET", "")


def lambda_handler(event, context):
    """Entry-point invoked by AWS Lambda on every S3 event notification.

    Parameters
    ----------
    event : dict
        The S3 event payload delivered by the S3 notification configuration.
    context : LambdaContext
        Runtime information supplied by AWS Lambda.

    Returns
    -------
    dict
        A summary of the processed records.
    """
    logger.info("Received event: %s", json.dumps(event))

    if not DESTINATION_BUCKET:
        logger.error("DESTINATION_BUCKET environment variable is not set")
        raise EnvironmentError("DESTINATION_BUCKET environment variable is not set")

    results = []

    for record in event.get("Records", []):
        result = _process_record(record)
        results.append(result)

    return {
        "statusCode": 200,
        "body": json.dumps(
            {"message": "Processing complete", "processed": len(results), "results": results}
        ),
    }


def _process_record(record):
    """Process a single S3 event record.

    Downloads the object from the source bucket, logs metadata, and
    copies it to the destination bucket under a ``processed/`` prefix.

    Parameters
    ----------
    record : dict
        A single record from the S3 event ``Records`` list.

    Returns
    -------
    dict
        Metadata about the processed object.
    """
    source_bucket = record["s3"]["bucket"]["name"]
    raw_key = record["s3"]["object"]["key"]
    object_key = urllib.parse.unquote_plus(raw_key)
    object_size = record["s3"]["object"].get("size", 0)
    event_time = record.get("eventTime", "unknown")
    event_name = record.get("eventName", "unknown")

    logger.info(
        "Processing object: bucket=%s, key=%s, size=%s, event=%s, time=%s",
        source_bucket,
        object_key,
        object_size,
        event_name,
        event_time,
    )

    response = s3_client.get_object(Bucket=source_bucket, Key=object_key)
    body = response["Body"].read()
    content_type = response.get("ContentType", "application/octet-stream")

    destination_key = f"processed/{object_key}"

    s3_client.put_object(
        Bucket=DESTINATION_BUCKET,
        Key=destination_key,
        Body=body,
        ContentType=content_type,
    )

    logger.info(
        "Copied object to destination: bucket=%s, key=%s",
        DESTINATION_BUCKET,
        destination_key,
    )

    return {
        "source_bucket": source_bucket,
        "source_key": object_key,
        "destination_bucket": DESTINATION_BUCKET,
        "destination_key": destination_key,
        "size": object_size,
        "content_type": content_type,
    }
