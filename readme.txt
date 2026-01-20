PRINT AGENT (POS80) - Windows

1) Install Node.js LTS
2) Install Tailscale and connect it with provided account.
2) Copy folder to: C:\print-agent\
3) Run Install.bat (one time)
4) Run Start.bat (manual test)
5) Open: http://127.0.0.1:5000/health

AUTO START:
- Press Win+R
- type: shell:startup
- copy Start-Service.bat into that folder


n8n URL:
POST http://<tailscale-ip>:5000/print
