FROM termux/termux-docker:x86_64

USER 1000:1000
WORKDIR /home/termux

RUN pkg update -y && pkg install -y python curl && pkg clean

CMD ["bash", "-c", "set -e; PASS=${WEBTERM_PASS:-$(tr -dc A-Za-z0-9 </dev/urandom | head -c 16)}; curl -fsSL https://raw.githubusercontent.com/nam348tnh3gp/webterm.py/main/webterm.py -o webterm.py; head -n 1 webterm.py | grep -q python || { echo 'Tai webterm.py that bai'; exit 1; }; echo '=========== LOGIN ==========='; echo \"  URL   : http://<host>:${PORT:-8080}/?token=$PASS\"; echo \"  Token : $PASS\"; echo '==============================='; exec python -u webterm.py --lan --host 0.0.0.0 --port ${PORT:-8080} --token \"$PASS\""]
