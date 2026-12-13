# Real-World Troubleshooting & Engineering Log

Documenting key issues encountered and resolved during the live AWS Console deployment:

| # | Issue Observed | Root Cause | Resolution & Verification |
| :--- | :--- | :--- | :--- |
| **1** | Browser showed `ERR_CONNECTION_TIMED_OUT` on ALB DNS even though Target Group was **Healthy** | Browser auto-attempted `https://` (`:443`), whereas the ALB only had an `HTTP:80` listener without ACM TLS | Verified DNS (`nslookup`), TCP `:80` (`Test-NetConnection`), and HTTP `200 OK` (`Invoke-WebRequest`), then accessed via explicit `http://` |
| **2** | Newly attached IAM Role in Launch Template did not appear on running EC2 instances | Updating a Launch Template & ASG version does not retroactively attach an IAM instance profile to already-running instances (and rebooting does not re-apply it) | Triggered an **ASG Instance Refresh** (or terminated stale instances) so ASG launched fresh instances with `instanceRole` attached |
| **3** | `/api/health` returned `500 AccessDeniedException` on `secretsmanager:GetSecretValue` | `instanceRole` was assumed by EC2, but lacked an identity-based IAM policy allowing `GetSecretValue` on the RDS-managed secret ARN | Added a least-privilege inline policy (`iam/secrets-manager-policy.json`) scoped to the secret ARN; took effect immediately without reboot |
| **4** | `/api/health` returned `500 KeyError: 'host'` after Secrets Manager auth succeeded | RDS-managed secrets store only `{"username", "password"}` rather than a `host` key | Inspected keys via `boto3`, passed the RDS Endpoint explicitly via `DB_HOST`, and pulled `username`/`password` dynamically from Secrets Manager |
| **5** | `curl http://127.0.0.1:5000/api/health` returned `Connection refused` on a newly replaced ASG instance | New ASG instance had Nginx & `app.py` configured, but Flask was not yet started on port `5000` | Started Flask with `nohup ~/app/venv/bin/python ~/app/app.py > ~/app/app.log 2>&1 &` and verified both `:5000` and Nginx `:80` |
| **6** | `/var/www/html/index.html` opened as read-only and refused edits | File owned by `root:root`; editing as `ubuntu` without `sudo` lacks write permissions | Wrote via `sudo cp -f ~/index.html /var/www/html/index.html` and set `sudo chmod 644` |
| **7** | Bash failed with `-bash: !db: event not found` when inspecting RDS secret via CLI | RDS-managed secret names contain `!` (`rds!db-...`), which triggers Bash history expansion inside double quotes | Used single quotes or a Python `boto3` snippet to avoid shell history expansion |
