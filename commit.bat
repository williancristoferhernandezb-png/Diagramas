@echo off
cd C:\Users\INTEL\.t3\scratch\2026-11-28-file-c-users-intel-appdata-d5f775f7\Diagramas-github
git add -A
git commit -m "feat: persistencia de botes y fix vault popup" -m "- Backend: saveBotes guarda botes en .botes-data.json tras cada mutacion" -m "- Backend: saveServerState persiste usdcMint en .server-state.json" -m "- Frontend: vault popup muestra direccion y balance del bote del grupo" -m "- Frontend: nuevo campo bovedaPublicKey en modelo Group" -m "- .gitignore: excluir archivos de datos locales"
git push origin main
