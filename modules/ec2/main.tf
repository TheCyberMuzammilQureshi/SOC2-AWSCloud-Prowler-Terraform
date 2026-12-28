# Use latest Amazon Linux 2023 if no AMI supplied
data "aws_ami" "al2023" {
  most_recent = true
  owners      = ["amazon"]
  filter {
    name   = "name"
    values = ["al2023-ami-*-x86_64"]
  }
  filter {
    name   = "state"
    values = ["available"]
  }
}

locals {
  resolved_ami = var.ami_id != null ? var.ami_id : data.aws_ami.al2023.id
}

# Encrypted root volume
resource "aws_instance" "this" {
  ami                         = local.resolved_ami
  instance_type               = var.instance_type
  subnet_id                   = var.subnet_id
  vpc_security_group_ids      = [var.security_group_id]
  iam_instance_profile        = var.iam_instance_profile
  key_name                    = var.key_name
  associate_public_ip_address = false  # private subnet only

  # IMDSv2 required (blocks SSRF metadata theft)
  metadata_options {
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
    http_endpoint               = "enabled"
  }

  root_block_device {
    encrypted   = true
    volume_type = "gp3"
    volume_size = 30
  }

  # User data: install and start SSM agent, enable CloudWatch agent
  user_data = base64encode(<<-EOF
    #!/bin/bash
    set -e
    dnf update -y
    dnf install -y amazon-cloudwatch-agent amazon-ssm-agent
    systemctl enable --now amazon-ssm-agent
    systemctl enable --now amazon-cloudwatch-agent
  EOF
  )

  tags = { Name = "${var.project_name}-${var.environment}-ec2" }
}

# Separate encrypted data volume
resource "aws_ebs_volume" "data" {
  availability_zone = aws_instance.this.availability_zone
  size              = 50
  type              = "gp3"
  encrypted         = true
  tags              = { Name = "${var.project_name}-${var.environment}-data-vol" }
}

resource "aws_volume_attachment" "data" {
  device_name = "/dev/sdf"
  volume_id   = aws_ebs_volume.data.id
  instance_id = aws_instance.this.id
}
