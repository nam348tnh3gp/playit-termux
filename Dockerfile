FROM termux/termux-docker:x86_64

CMD ["bash", "-c", "WEB_PASS=${TTYD_PASS:-$(tr -dc A-Za-z0-9 </dev/urandom | head -c 16)}; WEB_USER=${TTYD_USER:-admin}; pkg install -y ttyd git curl nano; echo; echo \"=========== LOGIN: $WEB_USER / $WEB_PASS ===========\"; echo; exec ttyd -W -O -p ${PORT:-10000} -c \"$WEB_USER:$WEB_PASS\" bash"]
