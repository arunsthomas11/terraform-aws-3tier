# 3-Tier Web Application on AWS with Terraform

Infrastructure as Code for a highly available 3-tier web application: **load balancer tier, application tier (Auto Scaling EC2), and database tier (RDS MySQL)**, all inside a custom VPC. Everything is created, changed and destroyed with Terraform, using reusable modules and remote state in S3.

## Architecture

```mermaid
flowchart TB
  user([Internet user]) --> alb
  subgraph vpc["VPC 10.0.0.0/16 (2 Availability Zones)"]
    subgraph pub["Public subnets"]
      alb["Application Load Balancer"]
      nat["NAT gateway"]
    end
    subgraph app["Private app subnets"]
      asg["Auto Scaling group: EC2 (Apache + PHP)"]
    end
    subgraph db["Private DB subnets (no internet route)"]
      rds[("RDS MySQL")]
    end
  end
  alb -->|HTTP 80| asg
  asg -->|MySQL 3306| rds
  asg -.->|outbound via| nat
  sm["Secrets Manager (DB password)"] -.-> asg
  s3["S3 bucket: Terraform state"] -.- tf["terraform apply"]
```

## What it demonstrates
- **Networking:** VPC, 3 subnet tiers across 2 AZs, internet gateway, NAT gateway, route tables (database subnets have no internet route)
- **Security:** security-group chaining (internet -> ALB -> app -> DB, each tier accepts traffic only from the tier before it), IMDSv2, no SSH (Session Manager instead), DB password generated and stored by RDS in Secrets Manager (never in code or state files)
- **Compute:** launch template, Auto Scaling group with ELB health checks, CPU target-tracking scaling, rolling instance refresh
- **Database:** RDS MySQL with encryption, private subnets, subnet group
- **Terraform practices:** modules, variables, outputs, remote state with S3 native locking, default tags, version pinning

## Layout
```
bootstrap/        creates the S3 bucket for remote state (run once)
envs/dev/         the environment: wires the modules together
modules/vpc/      VPC, subnets, gateways, route tables
modules/web/      ALB, target group, launch template, ASG, IAM role, security groups
modules/database/ RDS MySQL, subnet group, security group
```

## Prerequisites
- Terraform 1.10 or newer, AWS CLI, an AWS account and an IAM user with permissions for EC2, VPC, RDS, ELB, IAM, S3 and Secrets Manager
- `aws sts get-caller-identity` must work

## Deploy
```bash
# 1. Create the remote-state bucket (once). Pick a globally unique name.
cd bootstrap
terraform init
terraform apply -var="bucket_name=YOUR-UNIQUE-NAME-tfstate"

# 2. Deploy the environment
cd ../envs/dev
cp backend.hcl.example backend.hcl          # put your bucket name inside
terraform init -backend-config=backend.hcl
terraform fmt -recursive
terraform validate
terraform plan
terraform apply
```
When it finishes, open the `app_url` output. Wait 3 to 5 minutes after apply, because the instances need time to boot and install packages. The page shows a visit counter stored in RDS and the name of the instance that served the request (refresh to see the load balancer switch instances).

## Test it
- Refresh the page several times: the instance name changes (load balancing) and the counter keeps growing (database works)
- In the console, terminate one instance: the Auto Scaling group replaces it and the site stays up
- Confirm the database is not reachable from the internet (no public IP, private subnets, security group allows only the app tier)

## Cost (approximate, US West Oregon)
About $2.50 to $3.50 per day while running (NAT gateway, load balancer, 2 small EC2 instances, a small RDS instance). **Destroy it when you are done.**

## Destroy
```bash
cd envs/dev
terraform destroy
```
Check afterwards that no NAT gateways, load balancers, Elastic IPs or volumes are left in the console. The state bucket in `bootstrap/` costs almost nothing and can stay.

## Design decisions and trade-offs
- **Single NAT gateway** by default to save money. Set `single_nat_gateway = false` for one per AZ (high availability)
- **RDS single-AZ** by default. Set `db_multi_az = true` for a standby in a second AZ
- **skip_final_snapshot and no deletion protection** are lab settings so `terraform destroy` works. Do not use them in production
- **HTTP only.** A real deployment would add an ACM certificate and an HTTPS listener with a redirect from port 80

## Possible improvements
- HTTPS with ACM and Route 53
- CloudWatch alarms and an SNS notification
- A GitHub Actions workflow that runs `terraform fmt`, `validate` and `plan` on pull requests
- WAF in front of the load balancer
- Separate `staging` and `prod` environments reusing the same modules
