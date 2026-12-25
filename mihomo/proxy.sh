#!/bin/sh

export http_proxy="http://127.0.0.1:8888"
export https_proxy="$http_proxy"
export all_proxy="socks5h://127.0.0.1:8888"

export HTTP_PROXY="$http_proxy"
export HTTPS_PROXY="$https_proxy"
export ALL_PROXY="$all_proxy"

export no_proxy="localhost,127.0.0.1,::1"
export NO_PROXY="$no_proxy"

echo "代理已开启：127.0.0.1:8888"