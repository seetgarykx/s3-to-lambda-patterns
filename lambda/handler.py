"""
Sovereign Cloud - S3 Event Consumer Lambda Handler
Optimized for AWS Lambda execution in ap-southeast-1 (Singapore).

This handler processes S3 object notifications routed through Amazon EventBridge.
It replaces the legacy Node.js 14.x pattern with a production-grade Python 3.12
implementation that follows AWS Lambda best practices.
"""

import json
import logging
import os
import urllib.parse
from typing import Any

import boto3
from botocore.config import Config

# ---------------------------------------------------------------------------
# Module-level initialisation (runs once per cold start)
# ---------------------------------------------------------------------------

LOG_LEVEL = os.environ.get("LOG_LEVEL", "INFO")
logger = logging.getLogger(__name__)
logger.setLevel(LOG_LEVEL)

SOVEREIGN_REGION = os.environ.get("AWS_SOVEREIGN_REGION", "ap-southeast-1")

_boto_config = Config(
    region_name=SOVEREIGN_REGION,
    retries={"max_attempts": 3, "mode": "adaptive"},
)

# Reuse the client across invocations (connection pooling)
s3_client = boto3.client("s3", config=_boto_config)

DESTINATION_BUCKET = os.environ.get("DESTINATION_BUCKET", "")


# ---------------------------------------------------------------------------
# Helper functions
# ---------------------------------------------------------------------------


def _extract_s3_metadata(detail: dict[str, Any]) -> dict[str, str]:
    """Extract and decode bucket name and object key from an EventBridge detail.

    Supports both native S3-to-EventBridge notifications ("Object Created")
    and legacy CloudTrail-based events ("AWS API Call via CloudTrail").
    """
    # Native S3-to-EventBridge schema (detail-type: "Object Created")
    bucket_info = detail.get("bucket", {})
    object_info = detail.get("object", {})
    bucket_name = bucket_info.get("name", "")
    object_key = urllib.parse.unquote_plus(object_info.get("key", ""))

    # Fallback: legacy CloudTrail-based schema
    if not bucket_name:
        request_params = detail.get("requestParameters", {})
        bucket_name = request_params.get("bucketName", "")
        object_key = urllib.parse.unquote_plus(
            request_params.get("key", "")
        )

    return {"bucket": bucket_name, "key": object_key}


def _process_object(bucket: str, key: str) -> dict[str, Any]:
    """
    Core processing logic for each S3 object.

    Copies the newly uploaded object from the source bucket to the
    configured destination bucket, preserving the original key.
    Returns metadata about the operation for downstream consumers.
    """
    if not DESTINATION_BUCKET:
        logger.info(
            "DESTINATION_BUCKET not set; skipping copy for s3://%s/%s",
            bucket,
            key,
        )
        return {
            "status": "skipped",
            "reason": "DESTINATION_BUCKET not configured",
            "source": f"s3://{bucket}/{key}",
        }

    copy_source = {"Bucket": bucket, "Key": key}
    s3_client.copy_object(
        CopySource=copy_source,
        Bucket=DESTINATION_BUCKET,
        Key=key,
        ServerSideEncryption="aws:kms",
    )
    logger.info(
        "Copied s3://%s/%s -> s3://%s/%s",
        bucket,
        key,
        DESTINATION_BUCKET,
        key,
    )
    return {
        "status": "copied",
        "source": f"s3://{bucket}/{key}",
        "destination": f"s3://{DESTINATION_BUCKET}/{key}",
    }


# ---------------------------------------------------------------------------
# Lambda entry point
# ---------------------------------------------------------------------------


def handler(event: dict[str, Any], context: Any) -> dict[str, Any]:
    """
    AWS Lambda handler for S3 events routed via Amazon EventBridge.

    Parameters
    ----------
    event : dict
        EventBridge event payload containing S3 PutObject details.
    context : LambdaContext
        Runtime information supplied by the Lambda service.

    Returns
    -------
    dict
        Summary of processing results and invocation metadata.
    """
    logger.info("Event received: %s", json.dumps(event, default=str))

    detail_type = event.get("detail-type", "")
    detail = event.get("detail", {})

    # Accept native S3 EventBridge notifications and legacy CloudTrail events
    supported_types = {"Object Created", "AWS API Call via CloudTrail"}
    if detail_type not in supported_types:
        # For CloudTrail events, also check the eventName field
        event_name = detail.get("eventName", "")
        if event_name != "PutObject":
            logger.warning(
                "Unsupported detail-type: %s (eventName: %s) — skipping",
                detail_type,
                event_name,
            )
            return {
                "statusCode": 200,
                "body": {
                    "message": "Unsupported event type",
                    "detail-type": detail_type,
                },
            }

    metadata = _extract_s3_metadata(detail)
    bucket = metadata["bucket"]
    key = metadata["key"]

    if not bucket or not key:
        logger.error("Missing bucket or key in event detail")
        return {
            "statusCode": 400,
            "body": {"error": "Missing bucket or key in event payload"},
        }

    result = _process_object(bucket, key)

    response = {
        "statusCode": 200,
        "body": {
            "message": "Event processed successfully",
            "region": SOVEREIGN_REGION,
            "result": result,
            "requestId": context.aws_request_id if context else "local",
        },
    }
    logger.info("Response: %s", json.dumps(response, default=str))
    return response
