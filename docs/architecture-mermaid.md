# Mermaid Architecture & Sequence Diagrams

GitHub renders Mermaid diagrams natively inside Markdown files.

## 1. Three-Tier VPC Topology

```mermaid
flowchart TB
    User([Internet Users]) -->|HTTP :80| IGW[Internet Gateway]
    Admin([Admin SSH]) -->|SSH :22| IGW

    subgraph VPC["Custom VPC (10.0.0.0/16 - ap-south-1)"]
        IGW --> ALB[Application Load Balancer<br/>Public Subnets: 1a & 1b]
        IGW --> Bastion[Bastion Host<br/>Public Subnet 1a]

        subgraph PublicTier["Public Subnets (IGW + S3 Endpoint)"]
            ALB
            Bastion
            NAT[NAT Gateway]
            S3EP[S3 Gateway Endpoint]
        end

        subgraph AppTier["Private App Subnets (NAT Gateway Route) — ASG (Min 1, Desired 2, Max 4)"]
            EC2A[EC2 Instance AZ-1a<br/>Nginx :80 → Flask :5000]
            EC2B[EC2 Instance AZ-1b<br/>Nginx :80 → Flask :5000]
        end

        subgraph DBTier["Private DB Subnets (Local Route Only — Isolated)"]
            RDS[(Amazon RDS MySQL :3306<br/>RDS DB Subnet Group)]
        end

        ALB -->|HTTP :80 - SG Chained| EC2A
        ALB -->|HTTP :80 - SG Chained| EC2B
        Bastion -->|SSH :22 - SG Chained| EC2A
        Bastion -->|SSH :22 - SG Chained| EC2B
        EC2A -->|MySQL :3306 - SG Chained| RDS
        EC2B -->|MySQL :3306 - SG Chained| RDS
        EC2A -.->|Outbound HTTPS via NAT| NAT
        EC2B -.->|Outbound HTTPS via NAT| NAT
    end

    NAT -.->|Boto3 GetSecretValue| SM[AWS Secrets Manager]
    IAM[IAM Role: instanceRole] -.->|Instance Profile| EC2A
    IAM -.->|Instance Profile| EC2B
```

## 2. `/api/health` Request Sequence

```mermaid
sequenceDiagram
    autonumber
    actor User as Browser / Client
    participant ALB as Public ALB (:80)
    participant Nginx as Private EC2 Nginx (:80)
    participant Flask as Private EC2 Flask (:5000)
    participant SM as AWS Secrets Manager
    participant RDS as Private RDS MySQL (:3306)

    User->>ALB: GET http://<ALB-DNS>/api/health
    ALB->>Nginx: Forward HTTP :80 (Target Group)
    Nginx->>Flask: proxy_pass http://127.0.0.1:5000/api/health
    Flask->>SM: GetSecretValue (via IAM instanceRole + NAT GW)
    SM-->>Flask: JSON {username, password}
    Flask->>RDS: PyMySQL connect :3306 + SELECT VERSION(), NOW()
    RDS-->>Flask: MySQL Version & Server Time
    Flask-->>Nginx: HTTP 200 JSON Payload
    Nginx-->>ALB: HTTP 200 JSON Payload
    ALB-->>User: HTTP 200 {"status": "3-Tier Connection Successful!"}
```
