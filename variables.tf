# --- Deployment region ---
variable "region" {
  description = "AWS region to deploy into (e.g., ap-southeast-1)"
  type        = string
}

# --- Target VPC ---
variable "vpc_id" {
  description = "Target VPC ID (must contain at least one subnet tagged Tier=public)"
  type        = string
}

# --- Existing EC2 key pair name ---
variable "key_name" {
  description = "Name of an existing EC2 key pair in AWS (matches your local PEM file, e.g., test)"
  type        = string
  default     = "test"
}

# --- SSH access controls ---
variable "ssh_cidr_ipv4" {
  description = "IPv4 CIDR allowed for inbound SSH (default allows all; tighten in production)"
  type        = string
  default     = "0.0.0.0/0"
}


variable "ami_id" {
  description = "AMI ID to use for the EC2 instance (e.g., Amazon Linux 2023)"
  type        = string
}
