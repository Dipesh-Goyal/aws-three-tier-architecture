# AWS Management Console — Step-by-Step Build Guide

This document records the exact step-by-step configuration performed in the **AWS Management Console** (Region: `ap-south-1` / Mumbai) without Terraform.

---

## Phase 1: VPC, Subnets, Gateways & Route Tables

1. **Create VPC (`three-tier-architecture-vpc`, `10.0.0.0/16`)**
   - Navigate to **VPC Console → Create VPC → VPC and more** (or build components individually).
   - Enable DNS hostnames and DNS resolution.
   - Span **2 Availability Zones**: `ap-south-1a` and `ap-south-1b`.
2. **Create 6 Subnets (3 Tiers × 2 AZs)**
   - **2 Public Subnets:** `three-tier-architecture-subnet-public1-ap-south-1a`, `three-tier-architecture-subnet-public2-ap-south-1b` (for ALB, NAT Gateways, Bastion Host).
   - **2 Private Application Subnets:** `three-tier-architecture-subnet-private1-ap-south-1a`, `three-tier-architecture-subnet-private2-ap-south-1b` (for ASG EC2 servers).
   - **2 Private Database Subnets:** `three-tier-architecture-subnet-private3-ap-south-1a`, `three-tier-architecture-subnet-private4-ap-south-1b` (for Amazon RDS MySQL).
3. **Configure Gateways & Endpoints**
   - Attach an **Internet Gateway (`three-tier-architecture-igw`)** to the VPC.
   - Deploy **NAT Gateways** in the Public Subnets (`nat-public1-ap-south-1a`, `nat-public2-ap-south-1b`) with Elastic IPs for Multi-AZ outbound resilience.
   - Create an **S3 Gateway VPC Endpoint (`three-tier-architecture-vpce-s3`)** associated with the private application route tables.
4. **Associate Tiered Route Tables**
   - **Public Route Table (`rtb-public`):** `10.0.0.0/16 -> Local`, `0.0.0.0/0 -> IGW`.
   - **Private App Route Tables (`rtb-private1-ap-south-1a`, `rtb-private2-ap-south-1b`):** `10.0.0.0/16 -> Local`, `0.0.0.0/0 -> NAT Gateway`, `S3 Prefix -> vpce-s3`.
   - **Private DB Route Tables (`rtb-private3-ap-south-1a`, `rtb-private4-ap-south-1b`):** `10.0.0.0/16 -> Local` **only** (strictly isolated; no internet route).

![AWS VPC Resource Map](../screenshots/vpc-resource-map.png)

---

## Phase 2: Security Groups (Chained Architecture)

Create four Security Groups inside the VPC:

1. **`sg-alb` (Application Load Balancer)**
   - Inbound: `HTTP (TCP 80)` from `0.0.0.0/0`.
2. **`sg-bastion` (Bastion Host)**
   - Inbound: `SSH (TCP 22)` from Admin IP (`/32`).
3. **`sg-app-ec2` (Auto Scaling Group EC2 Servers)**
   - Inbound: `HTTP (TCP 80)` from **`sg-alb`** (Security Group ID reference).
   - Inbound: `SSH (TCP 22)` from **`sg-bastion`**.
4. **`sg-rds-db` (Amazon RDS Database)**
   - Inbound: `MySQL/Aurora (TCP 3306)` from **`sg-app-ec2`** only.

---

## Phase 3: Bastion Host, IAM Role, Launch Template & Auto Scaling

1. **Launch Bastion Host**
   - Launch a lightweight Ubuntu EC2 instance in `public1-ap-south-1a` with a public IPv4 address, key pair, and `sg-bastion`.
2. **Create IAM Role (`instanceRole`)**
   - Navigate to **IAM → Roles → Create role → AWS service → EC2**.
   - Attach an inline policy (`iam/secrets-manager-policy.json`) granting `secretsmanager:GetSecretValue` on the RDS secret ARN.
3. **Create Target Group**
   - Navigate to **EC2 → Target Groups → Create target group**.
   - Target type: **Instances**, Protocol/Port: `HTTP:80`, Health check path: `/`, Success codes: `200`.
4. **Create Internet-Facing Application Load Balancer**
   - Navigate to **EC2 → Load Balancers → Create ALB**.
   - Scheme: **Internet-facing**, IPv4, mapped to both **Public Subnets** (`ap-south-1a`, `ap-south-1b`), attached to `sg-alb`.
   - Listener: `HTTP:80` forwarding to the Target Group.
5. **Create Launch Template**
   - AMI: Ubuntu LTS, Instance Type: `t3.micro` (or Free Tier eligible), Key pair attached, Security Group: `sg-app-ec2`.
   - Under **Advanced details**:
     - Select **IAM instance profile**: `instanceRole`.
     - Paste [`scripts/user-data.sh`](../scripts/user-data.sh) into **User data** so Nginx installs, starts, and deploys the HTML health check automatically on boot.
6. **Create Auto Scaling Group (ASG)**
   - Select the Launch Template (latest version).
   - Network: Select both **Private App Subnets** (`private1-ap-south-1a`, `private2-ap-south-1b`).
   - Load balancing: Attach to the existing **Target Group** and enable ELB health checks.
   - Group size: **Min: 1**, **Desired: 2**, **Max: 4**.
   - *(Tip: After updating a Launch Template version, run **Instance Refresh** in the ASG console so running instances rotate with the new IAM role and User Data.)*

---

## Phase 4: Private Database Tier (Amazon RDS + Secrets Manager)

1. **Create DB Subnet Group**
   - Navigate to **RDS → Subnet groups → Create DB subnet group**.
   - Select the VPC and include both **Private DB Subnets** (`private3-ap-south-1a`, `private4-ap-south-1b`).
2. **Launch Amazon RDS MySQL Instance**
   - Engine: **MySQL**, Port: `3306`.
   - Credentials management: Select **Managed in AWS Secrets Manager - most secure** with master username `admin` (automatically generates and manages the password lifecycle in Secrets Manager).
   - Connectivity: Custom VPC, new DB Subnet Group, **Public access: No**, Security Group: `sg-rds-db`.
   - Copy the generated **RDS Endpoint** (`<db-identifier>.xxxx.<YOUR_AWS_REGION>.rds.amazonaws.com`) and **Secret Name/ARN**.

![RDS Secrets Manager Credentials Settings](../screenshots/rds-secrets-manager-config.png)

---

## Phase 5: Application Server & Nginx Reverse Proxy Configuration

1. **SSH into a Private EC2 Instance via Bastion Host**
   ```bash
   # From local machine -> Bastion Host
   ssh -i <YOUR_KEY_PAIR>.pem <YOUR_SSH_USER>@<BASTION_PUBLIC_IP>

   # From Bastion Host -> Private App EC2
   ssh -i <YOUR_KEY_PAIR>.pem <YOUR_SSH_USER>@<PRIVATE_EC2_IP>
   ```
2. **Set Up Python Virtual Environment & Flask App**
   ```bash
   sudo apt update && sudo apt install -y python3-venv python3-pip
   mkdir -p ~/app && cd ~/app
   python3 -m venv venv
   source venv/bin/activate
   pip install -r requirements.txt
   ```
3. **Configure `app.py` and Start Backend on Port `5000`**
   - Export environment variables (or replace placeholders in `app/app.py`): `SECRET_NAME`, `AWS_REGION`, `DB_HOST`, `DB_PORT`, `DB_NAME`, `APP_HOST`, and `APP_PORT`.
   - Start Flask in the background:
     ```bash
     nohup ~/app/venv/bin/python ~/app/app.py > ~/app/app.log 2>&1 &
     ```
4. **Configure Nginx Reverse Proxy (`config/nginx-default.conf`)**
   - Serve static HTML at `/` and proxy `/api/health` to `http://127.0.0.1:5000`.
   - Validate and reload:
     ```bash
     sudo nginx -t && sudo systemctl reload nginx
     ```
5. **Verify End-to-End Through ALB**
   - Static Web UI: `http://<ALB_DNS_NAME>/`
   - Live RDS DB Health JSON: `http://<ALB_DNS_NAME>/api/health`
