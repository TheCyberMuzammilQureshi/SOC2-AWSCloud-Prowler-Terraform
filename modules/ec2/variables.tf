variable "project_name"         {}
variable "environment"          {}
variable "ami_id"               { default = null }
variable "instance_type"        { default = "t3.micro" }
variable "subnet_id"            {}
variable "security_group_id"    {}
variable "iam_instance_profile" {}
variable "key_name"             { default = null }
