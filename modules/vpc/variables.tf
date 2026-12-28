variable "project_name"       {}
variable "environment"        {}
variable "vpc_cidr"           {}
variable "public_subnets"     { type = list(string) }
variable "private_subnets"    { type = list(string) }
variable "availability_zones" { type = list(string) }
variable "allowed_ssh_cidrs" {
  type    = list(string)
  default = []
}
variable "aws_region"         { default = "ap-southeast-2" }
variable "kms_key_arn"        { default = "" }
