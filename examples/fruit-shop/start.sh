#!/bin/bash
# Runs at every start of the project; here it starts the price service. With exec, the stop signal goes straight to that program.
exec python3 shop-api/server.py
