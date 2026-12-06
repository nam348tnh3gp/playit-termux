FROM termux/termux-docker:x86_64

USER 1000:1000
WORKDIR /home/termux

RUN pkg update -y && pkg install -y python curl && pkg clean

CMD ["bash", "-c", "set -e; curl -fsSL https://raw.githubusercontent.com/nam348tnh3gp/webterm.py/main/webterm.py -o webterm.py; head -n 1 webterm.py | grep -q python || { echo 'Tai webterm.py that bai'; exit 1; }; echo '=========== WEBTERM READY ==========='; exec python -u webterm.py --lan --host 0.0.0.0 --port ${PORT:-8080}"]
