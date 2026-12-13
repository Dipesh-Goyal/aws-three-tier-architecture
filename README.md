# Three-Tier Highly Available AWS Architecture (Console Implementation)

![AWS](https://img.shields.io/badge/AWS-ap--south--1-FF9900?style=flat-square&logo=amazonaws&logoColor=white)
![Architecture](https://img.shields.io/badge/Architecture-3--Tier%20Multi--AZ-2563EB?style=flat-square)
![Provisioning](https://img.shields.io/badge/Provisioning-AWS%20Management%20Console-10B981?style=flat-square)
![Stack](https://img.shields.io/badge/Stack-Nginx%20%7C%20Flask%20%7C%20Boto3%20%7C%20RDS%20MySQL-0F172A?style=flat-square)

A production-style, **highly available Three-Tier Cloud Architecture** built end-to-end on **AWS (`ap-south-1` Mumbai)** via the **AWS Management Console**. The project demonstrates network isolation across 6 subnets in 2 Availability Zones, Security Group chaining, automated compute provisioning with Auto Scaling & Launch Templates, Nginx reverse proxying, and passwordless database connectivity using **IAM Roles** and **AWS Secrets Manager**.

---

## Architecture Diagrams

### 1. Three-Tier Multi-AZ AWS Architecture
![Three-Tier Highly Available AWS Architecture](diagrams/three-tier-aws-architecture.png)

### 2. VPC Route Tables & Security Group Chaining
![VPC Route Tables and Security Group Chaining](diagrams/vpc-routing-security-groups.png)

*(Interactive Mermaid versions are also included in [`docs/architecture-mermaid.md`](docs/architecture-mermaid.md) and render natively on GitHub.)*

---

## Key Architectural Highlights

| Layer | AWS Services / Components | Network & Security Configuration |
| :--- | :--- | :--- |
| **Network (VPC)** | Custom VPC (`three-tier-architecture-vpc`), 2 AZs (`ap-south-1a`, `ap-south-1b`), 6 Subnets | 2 Public Subnets, 2 Private App Subnets, 2 Private Isolated DB Subnets |
| **Presentation / Edge (Tier 1)** | Internet Gateway (IGW), Internet-Facing Application Load Balancer (ALB), Per-AZ NAT Gateways, Bastion Host | Public Route Table: `Local` + `0.0.0.0/0 -> IGW` |
| **Application / Compute (Tier 2)** | EC2 Auto Scaling Group (`Min: 1`, `Desired: 2`, `Max: 4`), Launch Template (User Data), Target Group, Nginx (`:80`), Python Flask (`:5000`), S3 Gateway Endpoint | Private App Route Tables (per AZ): `Local` + `0.0.0.0/0 -> NAT GW` + `S3 Prefix -> S3 Endpoint`; Inbound HTTP `:80` strictly from ALB SG; SSH `:22` strictly from Bastion SG |
| **Database (Tier 3)** | Amazon RDS (MySQL `8.4.11` on `:3306`), RDS DB Subnet Group across 2 AZs | Private DB Route Tables (`private3`, `private4`): **`Local` only** (zero internet access); Inbound `:3306` strictly from App EC2 SG |
| **Security & Identity** | AWS Secrets Manager (RDS-managed credentials), IAM Role (`instanceRole`) + Instance Profile, Security Group Chaining | Zero hardcoded DB credentials; EC2 retrieves secret dynamically via `boto3` using `secretsmanager:GetSecretValue` |

---

## End-to-End Request Flow

1. **Static Web UI & ALB Health Check (`GET /`)**:
   - External user sends HTTP (`:80`) request to the Internet-facing **ALB DNS**.
   - ALB forwards traffic to healthy private EC2 instances registered in the **Target Group**.
   - **Nginx** listening on port `80` serves `/var/www/html/index.html` (auto-provisioned via Launch Template User Data).
2. **Live Database Connectivity Check (`GET /api/health`)**:
   - User accesses `http://<ALB_DNS_NAME>/api/health`.
   - **Nginx** reverse-proxies `/api/health` to the local **Flask** application running on `127.0.0.1:5000`.
   - Flask uses **Boto3** and the EC2 instance's attached **IAM Role (`instanceRole`)** to fetch RDS credentials from **AWS Secrets Manager** (outbound over NAT Gateway).
   - Flask opens a MySQL (`:3306`) connection via **PyMySQL** to the private **Amazon RDS** instance, executes `SELECT VERSION(), NOW();`, and returns live JSON status.
3. **Administrative Access (SSH)**:
   - Admin connects via SSH (`:22`) to the **Bastion Host** in the Public Subnet, then hops via SSH into private EC2 application servers. Direct SSH from the internet to private instances is blocked.

---

## AWS Console Implementation Snapshots

### 1. VPC Resource Map (6 Subnets, Route Tables, IGW, NAT Gateways & S3 Endpoint)
Shows `three-tier-architecture-vpc` spanning `ap-south-1a` and `ap-south-1b` with dedicated route tables separating public (`igw`), private application (`nat-public1/2` + `vpce-s3`), and isolated database (`private3/4`, local-only) subnets:

![AWS VPC Resource Map](screenshots/vpc-resource-map.png)

### 2. RDS Credentials Managed in AWS Secrets Manager
Configured Amazon RDS to manage master credentials automatically in **AWS Secrets Manager** (eliminating hardcoded passwords in application code):

![RDS Secrets Manager Credentials Settings](screenshots/rds-secrets-manager-config.png)

---

## Live Verification Output

Both endpoints below were validated end-to-end through the public ALB DNS name before tearing down the AWS lab resources to follow cloud cost hygiene.

### 1. Application / Web Tier Health Check (`GET /`)
Served via the Internet-facing **ALB → Private Auto Scaling EC2 → Nginx (`:80`)**:

![ALB Web Tier Output](screenshots/alb-web-tier-output.jpg)

### 2. End-to-End Database Connectivity (`GET /api/health`)
Routed via **ALB → Nginx Reverse Proxy (`:80`) → Flask (`127.0.0.1:5000`) → IAM Role + AWS Secrets Manager → Private Amazon RDS MySQL (`:3306`)**:

![RDS API Health Check Output](screenshots/rds-api-health-output.png)

```json
{
  "db_server_time": "2026-12-12 11:41:24",
  "rds_mysql_version": "8.4.11",
  "status": "3-Tier Connection Successful (via Secrets Manager)!"
}
```

---

## Repository Structure

```text
aws-three-tier-architecture/
├── README.md                              # Project overview, diagrams, AWS snapshots & live outputs
├── .gitignore                             # Excludes venv, logs, keys (.pem), and env files
├── LICENSE                                # MIT License
├── diagrams/
│   ├── README.md                          # Architecture diagram index
│   ├── three-tier-aws-architecture.png    # Full Multi-AZ 3-Tier AWS Architecture diagram
│   └── vpc-routing-security-groups.png    # VPC Route Tables & Security Group Chaining diagram
├── screenshots/
│   ├── vpc-resource-map.png               # AWS VPC Resource Map (6 subnets, route tables, IGW, NATs, S3 EP)
│   ├── rds-secrets-manager-config.png     # Amazon RDS Secrets Manager credentials configuration
│   ├── alb-web-tier-output.jpg            # Live ALB root (/) Nginx + ASG healthy UI screenshot
│   └── rds-api-health-output.png          # Live ALB (/api/health) Flask + Secrets Manager + RDS JSON screenshot
├── docs/
│   ├── console-setup-guide.md             # Step-by-step AWS Console build walkthrough
│   ├── vpc-networking-and-security.md     # Subnet CIDRs, Route Tables, SG chaining & NACLs
│   ├── architecture-mermaid.md            # Native GitHub-renderable Mermaid diagrams
│   └── troubleshooting-log.md             # Real-world issues debugged & resolved
├── app/
│   ├── app.py                             # Flask + Boto3 + PyMySQL /api/health backend
│   └── requirements.txt                   # Python dependencies
├── config/
│   └── nginx-default.conf                 # Nginx reverse proxy (:80 -> static / & Flask :5000)
├── web/
│   └── index.html                         # Styled 3-tier status & ALB health check UI
├── scripts/
│   ├── user-data.sh                       # Launch Template User Data bootstrap script
│   └── verify-endpoints.ps1               # PowerShell verification commands (DNS, TCP, HTTP)
└── iam/
    └── secrets-manager-policy.json        # Least-privilege IAM policy for Secrets Manager
```

---

## Security Best Practices Implemented

- **Zero Public Database Exposure:** RDS sits in isolated private subnets (`private3`, `private4`) with local-only routing and `Public access = No`.
- **Security Group Chaining:** Dynamic ENI-based rules (`ALB SG -> App EC2 SG -> RDS DB SG`) instead of static IP allowlists, ensuring seamless Auto Scaling replacements.
- **No Hardcoded Credentials:** Database username and password are managed in AWS Secrets Manager and fetched at runtime via IAM Instance Profile.
- **Cost Management & Sanitized Configuration:** All live AWS resources were deleted after verification, and every script, configuration file, IAM policy, and license uses generic `<YOUR_...>` placeholders—containing zero personal details, Account IDs, regions, endpoints, ports, database names, secret ARNs, or `.pem` keys.

---

## Future Enhancements (Roadmap)

- [ ] **Infrastructure as Code (IaC):** Migrate the AWS Console setup into modular **Terraform** templates.
- [ ] **HTTPS / TLS Termination:** Attach a custom domain via **Route 53** and an SSL certificate via **AWS Certificate Manager (ACM)** on ALB port `443` with HTTP-to-HTTPS redirect.
- [ ] **Production WSGI & Systemd:** Run Flask behind **Gunicorn** managed by `systemd` in the Launch Template User Data.
- [ ] **Private AWS API Access:** Add an **Interface VPC Endpoint** for AWS Secrets Manager to eliminate NAT Gateway data transfer for secret lookups.
- [ ] **Session Manager:** Replace the SSH Bastion Host with **AWS Systems Manager (SSM) Session Manager** for keyless private instance access.
