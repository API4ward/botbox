#!/bin/bash
# 项目每次启动时运行，这里启动价格服务。用 exec，停项目时停止信号就直接到这个程序。
exec python3 shop-api/server.py
