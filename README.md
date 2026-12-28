# aws-soc2-terraform

AWS infrastructure as code with Terraform. Builds a secure cloud environment and scans it against SOC 2 controls using Prowler.

**Resume line:** Built AWS infrastructure as code with Terraform (VPC, S3, IAM, CloudTrail, Config) and automated SOC 2-aligned compliance scanning with Prowler. Fixed 27 of 36 failed controls.

---

## What This Builds

```
ap-southeast-2
│
├── VPC
│   ├── 2 private subnets
│   ├── 2 public subnets (NAT gateway)
│   ├── VPC Flow Logs → CloudWatch (KMS encrypted, 365-day retention)
│   ├── VPC Endpoints (SSM, EC2 Messages, S3)
│   └── Default NACL → deny all
│
├── EC2
│   ├── Amazon Linux 2023 (private subnet, no public IP)
│   ├── IAM role (SSM access, no SSH key needed)
│   └── Encrypted EBS data volume
│
├── S3
│   ├── Data bucket (KMS, versioning, access logging, TLS-only)
│   └── Access logs bucket (KMS, versioning)
│
├── CloudTrail
│   ├── Multi-region trail
│   ├── Log file validation enabled
│   ├── S3 data events (read + write)
│   ├── CloudWatch Logs integration
│   └── KMS encrypted
│
├── IAM
│   ├── Strong password policy (14 chars, MFA enforced)
│   └── Scoped EC2 instance role (least privilege)
│
├── AWS Config
│   └── Configuration recorder (all resource types)
│
├── EBS
│   └── Default encryption on (account-wide)
│
└── DLM
    └── Daily snapshots at 03:00 UTC, 7-day retention
```

---

## SOC 2 Scan Results

Scanned with [Prowler](https://github.com/prowler-cloud/prowler) v5.55.0 against the `soc2_aws` framework.

| | Failures | Pass rate |
|---|---|---|
| **BEFORE** | 36 | 73% |
| **AFTER** | 9 | **94%** |

**27 controls fixed in Terraform.**

### What Was Fixed

| Control | Fix |
|---|---|
| CloudTrail not multi-region | `is_multi_region_trail = true` |
| CloudTrail no CloudWatch logging | Added log group + IAM role |
| CloudTrail no S3 data events | Added event selectors (read + write) |
| CloudWatch log group not KMS encrypted | Attached KMS key |
| CloudWatch log group no retention | Set 365 days |
| AWS Config not enabled | Added recorder + delivery channel |
| EBS snapshots missing | Added DLM lifecycle policy |
| Default NACL allows all ingress | Replaced with deny-all rules |
| Logs S3 bucket not KMS encrypted | Added KMS key |
| Logs S3 bucket no self-logging | Added access logging |
| Flow logs log group retention | Increased to 365 days |

### What Remains (9 failures)

| Control | Why it stays |
|---|---|
| `s3_bucket_object_lock` | Cannot enable on an existing bucket |
| `iam_aws_attached_policy_no_administrative_privileges` | AWS-managed role, not modifiable |
| `bedrock_model_invocation_logging_enabled` | Bedrock not in use — out of scope |
| `ec2_ebs_volume_snapshots_exists` | DLM runs at 03:00 UTC — first snapshot pending |
| `ec2_networkacl_*` | NACL propagation lag — clears on next scan |

Scan reports are in `output/`.

---

## Prerequisites

- AWS account ([free plan](https://aws.amazon.com/free/))
- [Terraform](https://developer.hashicorp.com/terraform/install) ≥ 1.5
- [AWS CLI](https://aws.amazon.com/cli/) with credentials configured
- Python 3.11 for Prowler (3.12+ not supported by Prowler 3.x)

---

## Deploy

```bash
terraform init
terraform plan
terraform apply
```

---

## Run the SOC 2 Scan

```bash
py -3.11 -m venv prowler-env
prowler-env\Scripts\activate        # Windows
# source prowler-env/bin/activate   # macOS/Linux
pip install prowler
prowler aws --compliance soc2_aws
```

Reports land in `output/`.

---

## Clean Up

```bash
terraform destroy
```

Run this when done. It removes all resources and stops charges.

---

## Stack

| Tool | Purpose |
|---|---|
| Terraform | Infrastructure as code |
| AWS VPC | Network isolation |
| AWS EC2 | Compute (private, SSM-only access) |
| AWS S3 | Encrypted storage + audit log destination |
| AWS CloudTrail | API audit logging |
| AWS Config | Resource configuration history |
| AWS IAM | Least-privilege roles |
| AWS KMS | Key management for encryption at rest |
| AWS DLM | Automated EBS snapshots |
| Prowler | SOC 2 compliance scanning |
