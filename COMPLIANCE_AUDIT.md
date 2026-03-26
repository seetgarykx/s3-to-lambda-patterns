# Compliance Audit Report

**Project:** S3-to-Lambda Notification Utility Migration  
**Client:** Accenture Public Sector  
**Prepared by:** Lead Cloud Architect  
**Date:** 2026-03-26  
**Classification:** OFFICIAL – SENSITIVE  

---

## 1. Executive Summary

This document provides a compliance audit trail for the migration of a legacy S3 notification utility to a secure, serverless AWS Lambda environment. The infrastructure is provisioned exclusively in the **ap-southeast-1 (Singapore)** region to meet data sovereignty requirements and is defined as code using Terraform for full reproducibility and auditability.

All resources adhere to the principle of **least privilege** for IAM permissions and enforce **S3 Public Access Block** on every bucket to prevent accidental data exposure.

---

## 2. Scope

| Item | Detail |
|------|--------|
| AWS Region | `ap-southeast-1` (Singapore) |
| Infrastructure-as-Code | Terraform (`terraform/main.tf`) |
| Application Runtime | AWS Lambda, Python 3.12 |
| Storage | Amazon S3 (source and destination buckets) |
| Logging | Amazon CloudWatch Logs (90-day retention) |
| Source Repository | `seetgarykx/s3-to-lambda-patterns` |

---

## 3. Data Sovereignty Controls

| Control ID | Requirement | Implementation | Status |
|------------|-------------|----------------|--------|
| DS-001 | All resources must reside in ap-southeast-1 | Terraform `provider.aws.region` hard-coded to `ap-southeast-1` | **PASS** |
| DS-002 | No cross-region replication enabled | S3 buckets have no replication configuration | **PASS** |
| DS-003 | Lambda function deployed in ap-southeast-1 | `aws_lambda_function.processor` region inherited from provider | **PASS** |
| DS-004 | CloudWatch Logs scoped to ap-southeast-1 | Log group ARN restricted to `ap-southeast-1` | **PASS** |

---

## 4. S3 Security Controls

### 4.1 Public Access Block

All S3 buckets are configured with the full Public Access Block to prevent any public exposure of government data.

| Control ID | Setting | Source Bucket | Destination Bucket | Status |
|------------|---------|---------------|-------------------|--------|
| S3-001 | `block_public_acls` | `true` | `true` | **PASS** |
| S3-002 | `block_public_policy` | `true` | `true` | **PASS** |
| S3-003 | `ignore_public_acls` | `true` | `true` | **PASS** |
| S3-004 | `restrict_public_buckets` | `true` | `true` | **PASS** |

### 4.2 Encryption at Rest

| Control ID | Requirement | Implementation | Status |
|------------|-------------|----------------|--------|
| S3-005 | Server-side encryption enabled | AWS KMS (SSE-KMS) with bucket key on both buckets | **PASS** |
| S3-006 | Bucket versioning enabled | Versioning `Enabled` on source and destination buckets | **PASS** |

### 4.3 Terraform Resources

```
aws_s3_bucket_public_access_block.source
aws_s3_bucket_public_access_block.destination
aws_s3_bucket_server_side_encryption_configuration.source
aws_s3_bucket_server_side_encryption_configuration.destination
aws_s3_bucket_versioning.source
aws_s3_bucket_versioning.destination
```

---

## 5. IAM – Least Privilege Analysis

The Lambda execution role is constructed from **three narrowly scoped policies**. No wildcard (`*`) actions or resources are used.

### 5.1 Policy Breakdown

| Policy | Actions Granted | Resource Scope | Justification |
|--------|----------------|----------------|---------------|
| `s3-read-source` | `s3:GetObject` | `arn:aws:s3:::s3-lambda-patterns-source-prod/*` | Lambda must read uploaded objects from the source bucket |
| `s3-write-dest` | `s3:PutObject` | `arn:aws:s3:::s3-lambda-patterns-dest-prod/*` | Lambda must write processed objects to the destination bucket |
| `logging` | `logs:CreateLogGroup`, `logs:CreateLogStream`, `logs:PutLogEvents` | `arn:aws:logs:ap-southeast-1:*:log-group:/aws/lambda/s3-lambda-patterns-processor-prod:*` | Lambda must emit logs for operational monitoring and audit |

### 5.2 Trust Policy

The execution role's trust policy permits **only** `lambda.amazonaws.com` to assume the role. No other AWS service or account can assume this role.

### 5.3 Controls

| Control ID | Requirement | Implementation | Status |
|------------|-------------|----------------|--------|
| IAM-001 | No wildcard actions (`*`) in policies | All actions explicitly named | **PASS** |
| IAM-002 | No wildcard resources (`*`) in data policies | Resources scoped to specific bucket ARNs | **PASS** |
| IAM-003 | Trust policy limited to `lambda.amazonaws.com` | `aws_iam_policy_document.lambda_assume_role` | **PASS** |
| IAM-004 | Separate policies per concern | Three distinct policies (read, write, logging) | **PASS** |

---

## 6. Lambda Function Security

| Control ID | Requirement | Implementation | Status |
|------------|-------------|----------------|--------|
| LF-001 | Runtime is an AWS-supported, non-deprecated version | Python 3.12 | **PASS** |
| LF-002 | Timeout configured to prevent runaway costs | 60 seconds | **PASS** |
| LF-003 | Memory bounded | 256 MB | **PASS** |
| LF-004 | Environment variables do not contain secrets | Only `DESTINATION_BUCKET` (bucket name) | **PASS** |
| LF-005 | Function depends on IAM and log group provisioning | `depends_on` ensures correct ordering | **PASS** |

---

## 7. Logging and Monitoring

| Control ID | Requirement | Implementation | Status |
|------------|-------------|----------------|--------|
| LOG-001 | CloudWatch Log Group created explicitly | `aws_cloudwatch_log_group.lambda` | **PASS** |
| LOG-002 | Log retention period ≥ 90 days | `retention_in_days = 90` | **PASS** |
| LOG-003 | Application-level structured logging | Python `logging` module with INFO level | **PASS** |

---

## 8. Infrastructure-as-Code Governance

| Control ID | Requirement | Implementation | Status |
|------------|-------------|----------------|--------|
| IaC-001 | All infrastructure defined in code | Terraform `main.tf` – no manual console changes | **PASS** |
| IaC-002 | Provider version pinned | `hashicorp/aws ~> 5.0` | **PASS** |
| IaC-003 | Terraform version pinned | `>= 1.5.0` | **PASS** |
| IaC-004 | Resources tagged for cost allocation and audit | `common_tags` applied to all taggable resources | **PASS** |

---

## 9. File Inventory

| File | Purpose |
|------|---------|
| `lambda/lambda_function.py` | Python Lambda handler – processes S3 events |
| `terraform/main.tf` | Terraform configuration – all AWS resources |
| `COMPLIANCE_AUDIT.md` | This compliance audit document |

---

## 10. Remediation Items

No outstanding remediation items at the time of this audit.

| Priority | Finding | Status |
|----------|---------|--------|
| — | None | N/A |

---

## 11. Sign-Off

| Role | Name | Date |
|------|------|------|
| Lead Cloud Architect | ___________________ | 2026-03-26 |
| Government Auditor | ___________________ | ___________ |
| Security Reviewer | ___________________ | ___________ |

---

*End of Compliance Audit Report*
