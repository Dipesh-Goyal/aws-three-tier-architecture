#!/bin/bash
# EC2 Launch Template User Data Script
# Automatically installs Nginx, deploys the static health UI, and configures reverse proxying
# on every instance launched by the Auto Scaling Group.
# Replace all <YOUR_...> placeholders before attaching to a Launch Template.

set -euo pipefail

WEB_ROOT="<YOUR_WEB_ROOT>"
HTTP_PORT="<YOUR_HTTP_PORT>"
APP_HOST="<YOUR_APP_HOST>"
APP_PORT="<YOUR_APP_PORT>"

apt-get update -y
apt-get install -y nginx python3-venv python3-pip

mkdir -p "${WEB_ROOT}"

cat << 'EOF' > "${WEB_ROOT}/index.html"
<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0" />
  <title>3-Tier ALB Health Check</title>
  <style>
    * { box-sizing: border-box; margin: 0; padding: 0; }
    body {
      min-height: 100vh; display: flex; align-items: center; justify-content: center;
      padding: 24px; font-family: "Segoe UI", Roboto, Helvetica, Arial, sans-serif;
      background: linear-gradient(135deg, #0f172a 0%, #1d4ed8 50%, #0ea5e9 100%);
    }
    .container {
      width: 100%; max-width: 640px; background: #fff; border-radius: 20px;
      padding: 36px 32px; box-shadow: 0 24px 60px rgba(15, 23, 42, 0.35);
      border-top: 6px solid #10b981;
    }
    h1 { color: #0f172a; margin-bottom: 10px; }
    p { color: #475569; line-height: 1.6; }
  </style>
</head>
<body>
  <main class="container">
    <h1>OK - ASG Instance Healthy</h1>
    <p>Auto-configured via EC2 Launch Template User Data behind the Application Load Balancer.</p>
  </main>
</body>
</html>
EOF

chmod 644 "${WEB_ROOT}/index.html"

cat << EOF > /etc/nginx/sites-available/default
server {
    listen ${HTTP_PORT} default_server;
    listen [::]:${HTTP_PORT} default_server;

    root ${WEB_ROOT};
    index index.html;

    location / {
        try_files \$uri \$uri/ =404;
    }

    location /api/health {
        proxy_pass http://${APP_HOST}:${APP_PORT};
        proxy_set_header Host \$host;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto \$scheme;
    }
}
EOF

nginx -t
systemctl enable nginx
systemctl restart nginx
