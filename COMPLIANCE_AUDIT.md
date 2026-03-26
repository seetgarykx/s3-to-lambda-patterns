# Compliance Audit Report — Sovereign Cloud Migration

| Field             | Value                                              |
| :---------------- | :------------------------------------------------- |
| **Project**       | S3-to-Lambda Event Processing (Gov Migration)      |
| **AWS Region**    | `ap-southeast-1` (Singapore)                       |
| **IaC Tool**      | Terraform >= 1.5 / AWS Provider ~> 5.0             |
| **Runtime**       | Python 3.12 on AWS Lambda                          |
| **Classification**| Public Sector — Sovereign Cloud                    |

---

## 1. Data Sovereignty Controls

### 1.1 Region Lock — `ap-southeast-1`

All infrastructure is provisioned exclusively in the **Asia-Pacific (Singapore)** region. The Terraform provider block is hard-coded:

```hcl
provider "aws" {
  region = "ap-southeast-1"
}
```

The Lambda function's environment variable `AWS_SOVEREIGN_REGION` is set to `ap-southeast-1`, and the boto3 client is initialised with an explicit `Config(region_name=...)` to prevent inadvertent cross-region API calls.

**Risk Mitigated:** Data residency violation — all object storage, compute, event routing, and logging remain within a single sovereign jurisdiction.

### 1.2 No Multi-Region Replication

S3 Cross-Region Replication (CRR) is **not configured** on either bucket. Data does not leave `ap-southeast-1` at rest or during processing.

---

## 2. Identity and Access Management (IAM)

### 2.1 Least Privilege Principle

The Lambda execution role follows the principle of least privilege. Every IAM statement is scoped to the minimum required actions and resources:

| Statement ID       | Actions Granted                          | Resource Scope                          |
| :----------------- | :--------------------------------------- | :-------------------------------------- |
| `S3ReadSource`     | `s3:GetObject`, `s3:GetObjectVersion`    | Source bucket objects only (`/*`)        |
| `S3WriteDestination` | `s3:PutObject`                         | Destination bucket objects only (`/*`)   |
| `CloudWatchLogs`   | `logs:CreateLogStream`, `logs:PutLogEvents` | Function-specific log group only      |
| `KMSDecryptEncrypt`| `kms:Decrypt`, `kms:GenerateDataKey`     | Conditioned on `kms:ViaService = s3.ap-southeast-1.amazonaws.com` |

**What is NOT granted:**
- No `s3:DeleteObject`, `s3:ListBucket`, or `s3:PutBucketPolicy` permissions.
- No `s3:*` wildcard actions.
- No `iam:*`, `ec2:*`, or other service permissions.
- No `Resource: "*"` except for KMS, which is conditioned via `kms:ViaService`.

### 2.2 Trust Policy

The Lambda execution role's trust policy restricts `sts:AssumeRole` to **only** the `lambda.amazonaws.com` service principal. No cross-account or user-based assumption is permitted.

### 2.3 EventBridge Invocation Permission

The `aws_lambda_permission` resource restricts invocation of the Lambda function to the specific EventBridge rule ARN. No other principal or service can invoke the function.

---

## 3. S3 Security Controls

### 3.1 Public Access Block (All Four Flags Enabled)

Both the source and destination S3 buckets enforce a **complete Public Access Block**:

```hcl
resource "aws_s3_bucket_public_access_block" "source" {
  bucket                  = aws_s3_bucket.source.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}
```

| Setting                   | Value  | Effect                                                    |
| :------------------------ | :----- | :-------------------------------------------------------- |
| `block_public_acls`       | `true` | Rejects PUT requests that include a public ACL             |
| `block_public_policy`     | `true` | Rejects bucket policies that grant public access           |
| `ignore_public_acls`      | `true` | Ignores all existing public ACLs on the bucket and objects |
| `restrict_public_buckets` | `true` | Restricts access to bucket owner and AWS services only     |

**Risk Mitigated:** Accidental public exposure of government data via misconfigured ACLs or bucket policies.

### 3.2 Server-Side Encryption (SSE-KMS)

Both buckets enforce **SSE-KMS** encryption at rest with bucket key enabled for cost optimisation:

```hcl
rule {
  apply_server_side_encryption_by_default {
    sse_algorithm = "aws:kms"
  }
  bucket_key_enabled = true
}
```

The Lambda handler also explicitly sets `ServerSideEncryption="aws:kms"` on copy operations to ensure encryption in transit between buckets.

### 3.3 Versioning

Object versioning is **enabled** on both buckets. This provides:
- Protection against accidental overwrites and deletions.
- An audit trail of object mutations for forensic review.

### 3.4 No Force Destroy

Both buckets have `force_destroy = false`, preventing Terraform from accidentally deleting buckets that contain data.

---

## 4. Logging and Observability

### 4.1 CloudWatch Log Group

A dedicated CloudWatch Log Group is created with a **90-day retention policy** (configurable). Logs are scoped to the Lambda function and include:

- Full EventBridge event payloads (for audit reconstruction).
- Processing outcomes (copied, skipped, errors).
- AWS Request IDs for traceability.

### 4.2 X-Ray Tracing

Active tracing is enabled on the Lambda function (`tracing_config { mode = "Active" }`), providing end-to-end request visualisation for latency analysis and debugging.

### 4.3 Structured Logging

The Python handler uses the standard `logging` module with JSON-serialisable output, making logs queryable via CloudWatch Logs Insights.

---

## 5. Compute Security Controls

### 5.1 Reserved Concurrency

The Lambda function has `reserved_concurrent_executions = 10`, which:
- Prevents runaway invocations from exhausting account-level concurrency.
- Provides a blast-radius limit in case of event storms.

### 5.2 Timeout

The function timeout is set to **60 seconds** (configurable), preventing long-running or stuck invocations from accumulating cost.

### 5.3 Runtime

Python **3.12** is the specified runtime — a current, actively supported version receiving security patches from AWS.

---

## 6. Event Routing Security

### 6.1 EventBridge Rule Scope

The EventBridge rule filters events to **only** `Object Created` events on the designated source bucket. No other bucket, event type, or account can trigger the Lambda function.

```hcl
event_pattern = jsonencode({
  source      = ["aws.s3"]
  detail-type = ["Object Created"]
  detail = {
    bucket = {
      name = [aws_s3_bucket.source.id]
    }
  }
})
```

### 6.2 Migration from CloudTrail-Based Routing

The legacy pattern used `AWS::CloudTrail::Trail` with `EventSelectors` to route S3 data events through CloudTrail to EventBridge. The new architecture uses **native S3-to-EventBridge notifications** (GA since Nov 2021), which:

- Eliminates the CloudTrail dependency and associated logging bucket.
- Reduces attack surface (fewer resources, fewer IAM permissions).
- Lowers cost (no CloudTrail data event charges).

---

## 7. Infrastructure-as-Code Governance

### 7.1 Resource Tagging

All resources are tagged via the provider's `default_tags` block:

| Tag Key       | Value                    |
| :------------ | :----------------------- |
| `Project`     | `s3-to-lambda-sovereign` |
| `Environment` | `gov`                    |
| `ManagedBy`   | `terraform`              |
| `Compliance`  | `sovereign-cloud`        |

Tags enable cost allocation, resource grouping, and automated compliance scanning (e.g., AWS Config rules).

### 7.2 Terraform State

The configuration supports remote state backends (e.g., S3 + DynamoDB locking). It is **strongly recommended** to store Terraform state in an encrypted S3 bucket within `ap-southeast-1` with:
- Versioning enabled.
- Server-side encryption (SSE-KMS).
- Public Access Block enforced.
- Access restricted to the deployment pipeline's IAM role.

---

## 8. Summary of Controls Matrix

| Control Category       | Control                                 | Status      |
| :--------------------- | :-------------------------------------- | :---------- |
| Data Sovereignty       | Region locked to `ap-southeast-1`       | Enforced    |
| Data Sovereignty       | No cross-region replication             | Enforced    |
| Access Control         | Least privilege IAM policy              | Enforced    |
| Access Control         | Scoped Lambda invocation permission     | Enforced    |
| Encryption at Rest     | SSE-KMS on all S3 buckets               | Enforced    |
| Encryption in Transit  | KMS on S3 copy operations               | Enforced    |
| Public Exposure        | S3 Public Access Block (all 4 flags)    | Enforced    |
| Audit Trail            | CloudWatch Logs (90-day retention)      | Enforced    |
| Audit Trail            | S3 versioning on both buckets           | Enforced    |
| Observability          | X-Ray active tracing                    | Enforced    |
| Blast Radius           | Reserved concurrency limit              | Enforced    |
| IaC Governance         | Mandatory resource tagging              | Enforced    |
| Deletion Protection    | `force_destroy = false` on buckets      | Enforced    |

---

## 9. Recommendations for Production Hardening

1. **Enable AWS Config Rules** — Deploy managed rules such as `s3-bucket-public-read-prohibited`, `iam-policy-no-statements-with-admin-access`, and `lambda-function-settings-check`.
2. **Enable GuardDuty** — For anomaly detection on S3 data access patterns.
3. **Enable S3 Access Logging** — Log all access to the source and destination buckets to a separate logging bucket.
4. **Implement SCPs** — Use AWS Organizations Service Control Policies to deny any action outside `ap-southeast-1` at the account or OU level.
5. **Remote Terraform State** — Store `terraform.tfstate` in an encrypted, versioned S3 bucket with DynamoDB locking.
6. **VPC Endpoints** — If the Lambda function is deployed inside a VPC, use S3 Gateway endpoints to keep traffic off the public internet.

---

*Document generated as part of the Sovereign Cloud migration for the Accenture Public Sector account.*
