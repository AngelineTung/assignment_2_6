# --- Discover all subnets in the VPC ---
data "aws_subnets" "vpc" {
  filter {
    name   = "vpc-id"
    values = [var.vpc_id]
  }
  filter {
    name   = "state"
    values = ["available"]
  }
}

# --- Read each subnet to inspect attributes (incl. map_public_ip_on_launch) ---
data "aws_subnet" "by_id" {
  for_each = toset(data.aws_subnets.vpc.ids)
  id       = each.value
}

# --- Compute list of public subnets (no tags needed) ---
locals {
  public_subnet_ids = [
    for s in data.aws_subnet.by_id : s.id
    if s.map_public_ip_on_launch
  ]
}

# --- Guardrail: ensure at least one public subnet exists ---
resource "null_resource" "require_public_subnet" {
  lifecycle {
    precondition {
      condition     = length(local.public_subnet_ids) > 0
      error_message = "No public subnets (map_public_ip_on_launch=true) found in VPC ${var.vpc_id}."
    }
  }
}

# --- Choose the first public subnet and read its AZ ---
locals {
  subnet_id = local.public_subnet_ids[0]
}

data "aws_subnet" "chosen" {
  id = local.subnet_id
}


# --- Security group allowing SSH (tighten CIDRs in prod) ---
resource "aws_security_group" "ssh" {
  name        = "allow-ssh"
  description = "Allow SSH"
  vpc_id      = var.vpc_id

  ingress {
    from_port       = 22
    to_port         = 22
    protocol        = "tcp"
    cidr_blocks     = [var.ssh_cidr_ipv4]  
    description     = "SSH"
  }

  egress {
    from_port        = 0
    to_port          = 0
    protocol         = "-1"
    cidr_blocks      = ["0.0.0.0/0"]

  }

  tags = { Name = "allow-ssh" }
}

# --- EC2 instance in the chosen public subnet ---
resource "aws_instance" "server" {
  ami                         = var.ami_id
  instance_type               = "t3.micro"
  subnet_id                   = local.subnet_id
  vpc_security_group_ids      = [aws_security_group.ssh.id]
  key_name                    = var.key_name
  associate_public_ip_address = true

  tags = { Name = "tf-ssh-ec2" }
}

# --- 1 GB EBS volume in the SAME AZ as the subnet ---
resource "aws_ebs_volume" "extra" {
  availability_zone = data.aws_subnet.chosen.availability_zone
  size              = 1
  type              = "gp3"
  encrypted         = true

  tags = {
    Name      = "extra-1gb-${aws_instance.server.id}"
    ManagedBy = "terraform"
  }
}

# --- Attach volume to the instance ---
resource "aws_volume_attachment" "attach" {
  device_name                    = "/dev/sdf" # On Nitro shows as /dev/nvme1n1 in OS
  volume_id                      = aws_ebs_volume.extra.id
  instance_id                    = aws_instance.server.id
  force_detach                   = true
  stop_instance_before_detaching = false
}

# --- Guardrail: explicit AZ match (defensive) ---
resource "null_resource" "az_guardrail" {
  lifecycle {
    precondition {
      condition     = aws_ebs_volume.extra.availability_zone == data.aws_subnet.chosen.availability_zone
      error_message = "EBS volume and EC2 subnet are not in the same AZ."
    }
  }
}
