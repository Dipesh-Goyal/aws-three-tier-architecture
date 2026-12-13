# VPC Networking, Routing & Security Architecture

## 1. AWS Console VPC Resource Map

![AWS VPC Resource Map](../screenshots/vpc-resource-map.png)

## 2. Subnet Allocation (`three-tier-architecture-vpc` in `ap-south-1`)

| Tier | Subnet Name | Availability Zone | Routing Policy | Hosted Resources |
| :--- | :--- | :--- | :--- | :--- |
| **Public** | `three-tier-architecture-subnet-public1-ap-south-1a` | `ap-south-1a` | Local + IGW | ALB Node, NAT Gateway 1, Bastion Host |
| **Public** | `three-tier-architecture-subnet-public2-ap-south-1b` | `ap-south-1b` | Local + IGW | ALB Node, NAT Gateway 2 |
| **Private App** | `three-tier-architecture-subnet-private1-ap-south-1a` | `ap-south-1a` | Local + NAT GW 1 + S3 Endpoint | Auto Scaling EC2 (Nginx + Flask) |
| **Private App** | `three-tier-architecture-subnet-private2-ap-south-1b` | `ap-south-1b` | Local + NAT GW 2 + S3 Endpoint | Auto Scaling EC2 (Nginx + Flask) |
| **Private DB** | `three-tier-architecture-subnet-private3-ap-south-1a` | `ap-south-1a` | **Local Only (No Internet)** | Amazon RDS MySQL (DB Subnet Group) |
| **Private DB** | `three-tier-architecture-subnet-private4-ap-south-1b` | `ap-south-1b` | **Local Only (No Internet)** | Amazon RDS MySQL (DB Subnet Group) |

---

## 3. Route Tables Breakdown

### Public Route Table (`three-tier-architecture-rtb-public`)
| Destination | Target | Purpose |
| :--- | :--- | :--- |
| `10.0.0.0/16` | `local` | Intra-VPC communication |
| `0.0.0.0/0` | `three-tier-architecture-igw` | Public internet ingress/egress for ALB, NAT Gateways, and Bastion |

### Private Application Route Tables (`rtb-private1-ap-south-1a` & `rtb-private2-ap-south-1b`)
| Destination | Target | Purpose |
| :--- | :--- | :--- |
| `10.0.0.0/16` | `local` | Intra-VPC communication (ALB ↔ EC2 ↔ RDS) |
| `0.0.0.0/0` | `nat-public1-ap-south-1a` / `nat-public2-ap-south-1b` | Per-AZ outbound-only internet for `apt`, `pip`, and AWS Secrets Manager API calls |
| `pl-xxxx` (S3 Prefix List) | `three-tier-architecture-vpce-s3` | Private AWS backbone access to Amazon S3 without traversing NAT Gateways |

### Private Database Route Tables (`rtb-private3-ap-south-1a` & `rtb-private4-ap-south-1b`)
| Destination | Target | Purpose |
| :--- | :--- | :--- |
| `10.0.0.0/16` | `local` | Strictly internal VPC communication only; **zero internet or external egress path** |

---

## 4. Why Security Group Chaining Matters

Instead of hardcoding private EC2 IP addresses (which change every time Auto Scaling launches or terminates an instance), inbound rules reference **Security Group IDs (`sg-...`)**:

- AWS evaluates Security Group rules at the **Elastic Network Interface (ENI)** hypervisor layer.
- When the ASG spins up a new instance with `sg-app-ec2`, AWS automatically allows its ENI to receive port `80` from `sg-alb` and initiate port `3306` connections to `sg-rds-db`.
- No manual IP rule updates are ever required during scaling or instance replacement.

### Inbound Rules Matrix

| Security Group | Protocol / Port | Allowed Source | Notes |
| :--- | :--- | :--- | :--- |
| **ALB SG (`sg-alb`)** | TCP `80` (HTTP) | `0.0.0.0/0` | Public entry point (do not leave SSH `22` open on ALB SG) |
| **Bastion SG (`sg-bastion`)** | TCP `22` (SSH) | `<Admin-IP>/32` | Restricted administrative jump host |
| **App EC2 SG (`sg-app-ec2`)** | TCP `80` (HTTP) | `sg-alb` | Blocks direct access bypassing ALB |
| **App EC2 SG (`sg-app-ec2`)** | TCP `22` (SSH) | `sg-bastion` | Blocks SSH from outside Bastion |
| **RDS DB SG (`sg-rds-db`)** | TCP `3306` (MySQL) | `sg-app-ec2` | Isolates DB strictly to application servers |

---

## 5. Network ACLs & Endpoint Security Notes

- Default VPC NACL allows inbound and outbound traffic (`Rule 100: All Traffic -> Allow`) while Security Groups enforce fine-grained stateful filtering per tier.
- Keeping the S3 Gateway Endpoint attached to the **Private App Route Tables** (and restricted via VPC Endpoint Policy) while keeping the **Private DB Route Tables** strictly `local`-only minimizes attack surface and data-exfiltration risk.
