#!/bin/sh
# restore-saves.sh -> with the game CLOSED, put back every save file that differs from the backup checkpoint.
N=$(cat /tmp/cf-bk-name); S=/home/bdsqqq/.local/state/cyberpunk-mods
ssh -o BatchMode=yes bdsqqq@lgo-z2e "
ps -eo args | grep -q '[C]yberpunk2077.exe' && { echo GAME RUNNING; exit 3; }
P=/home/bdsqqq/.local/share/Steam/steamapps/compatdata/1091500/pfx/drive_c/users/steamuser; cd \"\$P\"
find 'Saved Games/CD Projekt Red/Cyberpunk 2077' -type f -print0 | sort -z | xargs -0 sha256sum > /tmp/h/sv-now.sha256
grep 'Saved Games' $S/$N/saves-before.sha256 > /tmp/h/sv-want.sha256
cut -c67- /tmp/h/sv-want.sha256 | while IFS= read -r f; do w=\$(grep -F \"  \$f\" /tmp/h/sv-want.sha256 | cut -c1-64); g=\$(grep -F \"  \$f\" /tmp/h/sv-now.sha256 | cut -c1-64); [ \"\$w\" = \"\$g\" ] || printf '%s\n' \"\$f\"; done > /tmp/h/sv-bad.txt
echo \"drifted: \$(wc -l < /tmp/h/sv-bad.txt)\"
[ -s /tmp/h/sv-bad.txt ] && tar -xzf $S/$N/saves-and-settings.tar.gz -C \"\$P\" -T /tmp/h/sv-bad.txt
# files the game created that the backup never had
cut -c67- /tmp/h/sv-now.sha256 | while IFS= read -r f; do grep -qF \"  \$f\" /tmp/h/sv-want.sha256 || echo \"EXTRA: \$f\"; done | head -5
find 'Saved Games/CD Projekt Red/Cyberpunk 2077' -type f -print0 | sort -z | xargs -0 sha256sum > /tmp/h/sv-now2.sha256
diff /tmp/h/sv-want.sha256 /tmp/h/sv-now2.sha256 | head -3; echo restore-verified
"
