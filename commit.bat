@echo off
cd C:\Users\INTEL\.t3\scratch\2026-11-28-file-c-users-intel-appdata-d5f775f7\Diagramas-github
git add -A
git commit -m "feat: deep link invitaciones y URL dinamica" -m "- Link de invitacion usa dominio actual en vez de splityield.app" -m "- Vercel rewrites para SPA routing en /b/CODE" -m "- Deep link: al abrir /b/CODE auto-une al grupo" -m "- store.dart lee pendingInviteCode de Uri.base al arrancar"
git push origin main
