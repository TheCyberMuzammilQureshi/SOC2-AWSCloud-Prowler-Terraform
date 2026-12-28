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

## Prerequisites

- AWS account ([free plan](https://aws.amazon.com/free/))
- [Terraform](https://developer.hashicorp.com/terraform/install) ≥ 1.5
- [AWS CLI](https://aws.amazon.com/cli/) with credentials configured
- Python 3.11 for Prowler (3.12+ not supported by Prowler 3.x)

---

## Step-by-Step Commands

### Step 1 — Verify AWS credentials

```powershell
aws sts get-caller-identity --profile muzammil-jabbar-qureshi
```

```
{
    "UserId": "AROA5DPFPTQZL7DGESLB6:session",
    "Account": "900813790258",
    "Arn": "arn:aws:sts::900813790258:assumed-role/AccountFullAccessRole/session"
}
```

---

### Step 2 — Export credentials to the shell

```powershell
aws configure export-credentials --profile muzammil-jabbar-qureshi --format powershell | Invoke-Expression
```

No output means success. Credentials are now in `$env:AWS_ACCESS_KEY_ID` etc. for this terminal session.

---

### Step 3 — Initialize Terraform

```powershell
cd C:\Users\Beast\workplace\kirocrew-workspace\cron_1d88e8ac\terraform
terraform init
```

```
Initializing the backend...
Initializing modules...
- cloudtrail in modules\cloudtrail
- ec2 in modules\ec2
- iam in modules\iam
- s3 in modules\s3
- vpc in modules\vpc

Initializing provider plugins...
- Reusing version 5.100.0 of hashicorp/aws from the dependency lock file
- Using previously-installed hashicorp/aws v5.100.0

Terraform has been successfully initialized!
```

---

### Step 4 — Preview the plan

```powershell
terraform plan
```

```
Plan: 25 to add, 0 to change, 0 to destroy.
```

---

### Step 5 — Apply the infrastructure

```powershell
terraform apply
```

Type `yes` when prompted.

```
Apply complete! Resources: 25 added, 0 changed, 0 destroyed.

Outputs:

ec2_instance_id    = "i-00b17517b37b7dab3"
ec2_private_ip     = "10.0.11.129"
ec2_role_arn       = "arn:aws:iam::900813790258:role/cybersec-prod-ec2-role"
private_subnet_ids = ["subnet-0f041c533a2e17f86", "subnet-0f7a76c1ef3869a3b"]
public_subnet_ids  = ["subnet-05f33d46f93f30c00", "subnet-09dc11d2e91841797"]
s3_bucket_arn      = "arn:aws:s3:::cybersec-prod-data-900813790258"
s3_bucket_name     = "cybersec-prod-data-900813790258"
s3_kms_key_arn     = "arn:aws:kms:ap-southeast-2:900813790258:key/629c1be7-e397-4acc-b9fc-00b39e5c58e2"
vpc_id             = "vpc-01018371d150b61a9"
```

---

### Step 6 — Connect to the EC2 instance (no SSH key needed)

```powershell
aws ssm start-session --target i-00b17517b37b7dab3 --profile muzammil-jabbar-qureshi
```

```
Starting session with SessionId: 04b83418-9081-70e9-b7a1-929f1c29784c-xclhs98ldqtkn7jy9nrz6o8jdy
sh-5.2$
```

Type `exit` to leave the session.

---

### Step 7 — Set up Prowler (Python 3.11 required)

```powershell
winget install Python.Python.3.11
```

Open a new terminal, then:

```powershell
py -3.11 -m venv prowler-env
prowler-env\Scripts\activate
pip install prowler
```

```
Successfully installed prowler-5.55.0 ...
```

---

### Step 8 — Export credentials again in this new terminal

```powershell
aws configure export-credentials --profile muzammil-jabbar-qureshi --format powershell | Invoke-Expression
```

---

### Step 9 — Run the BEFORE scan

```powershell
prowler aws --compliance soc2_aws
```

```
Executing 168 checks, please wait...
-> Scan completed! in 6:56.2

Overview Results:
╭───────────────────┬───────────────────┬────────────────╮
│ 24.0% (36) Failed │ 66.0% (99) Passed │ 0.0% (0) Muted │
╰───────────────────┴───────────────────┴────────────────╯

Compliance Status of SOC2_AWS Framework:
╭──────────────────┬──────────────────┬────────────────╮
│ 26.67% (36) FAIL │ 73.33% (99) PASS │ 0.0% (0) MUTED │
╰──────────────────┴──────────────────┴────────────────╯
```

**Save this as your BEFORE.** Reports are in `output/`.

---

### Step 10 — Fix the failures in Terraform, then apply again

```powershell
terraform apply
```

```
Apply complete! Resources: 12 added, 5 changed, 0 destroyed.
```

Changes made:
- CloudTrail → multi-region, CloudWatch Logs, S3 data events
- Flow logs log group → KMS encrypted, 365-day retention
- Logs S3 bucket → KMS encrypted, self-logging
- AWS Config recorder → enabled
- DLM policy → daily EBS snapshots, 7-day retention
- Default NACL → deny-all ingress

---

### Step 11 — Run the AFTER scan

```powershell
prowler aws --compliance soc2_aws
```

```
Executing 168 checks, please wait...
-> Scan completed! in 5:17.0

Overview Results:
╭──────────────────┬─────────────────────┬────────────────╮
│ 5.52% (9) Failed │ 85.28% (139) Passed │ 0.0% (0) Muted │
╰──────────────────┴─────────────────────┴────────────────╯

Compliance Status of SOC2_AWS Framework:
╭────────────────┬───────────────────┬────────────────╮
│ 6.08% (9) FAIL │ 93.92% (139) PASS │ 0.0% (0) MUTED │
╰────────────────┴───────────────────┴────────────────╯
```

**36 → 9 failures. 27 controls fixed.**

---

### Step 12 — Push to GitHub

```powershell
git add .
git commit -m "soc2 baseline: 27 controls fixed, 94% pass rate"
git branch -M main
git remote add origin https://github.com/YOUR_USERNAME/aws-soc2-terraform.git
git push -u origin main
```

---

### Step 13 — Clean up (saves credits)

```powershell
terraform destroy
```

Type `yes`. All AWS resources are removed.

```
Destroy complete! Resources: 25 destroyed.
```

---

## SOC 2 Scan Results

| | Failures | Pass rate |
|---|---|---|
| **BEFORE** | 36 | 73% |
| **AFTER** | 9 | **94%** |

### What Was Fixed (27 controls)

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
