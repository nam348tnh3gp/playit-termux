FROM termux/termux-docker:x86_64

RUN pkg update -y && pkg install -y python curl && pkg clean

CMD ["bash", "-c", "set -e; PASS=${TTYD_PASS:-$(tr -dc A-Za-z0-9 </dev/urandom | head -c 16)}; export WEBTERM_AUTH=\"${TTYD_USER:-admin}:$PASS\"; curl -fsSL https://raw.githubusercontent.com/nam348tnh3gp/webterm.py/main/webterm.py -o webterm.py; grep -q WEBTERM_AUTH webterm.py || { echo 'webterm.py chua co auth'; exit 1; }; echo \"=========== LOGIN: $WEBTERM_AUTH ===========\"; exec python -u webterm.py"]
