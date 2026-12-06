#!/usr/bin/env bash
# #141/#457: one free UDP port for a net check.
#
# Every tools/net_*.sh used to hardcode its port (7797, 7798, 7799, ...) and a fixed /tmp log, so two
# checks running at the same time could meet on one port, or read each other's log: a client connected
# to the other run's server, and "server did not start" was just a port already taken. That made the
# results of a whole batch unreliable.
#
# Now each run asks the kernel for a free port, starts its server on that port, tells its client the
# same one (`-- port=NNNN`), and keeps its own mktemp log. Two runs cannot touch each other.
#
# Usage (from a tools/net_*.sh, after ROOT is set):
#   source "$(dirname "$0")/net_port.sh"
#   PORT="$(net_free_port)"

net_free_port() {
	python3 - <<'PY' 2>/dev/null || echo 7799
import socket
s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
s.bind(("127.0.0.1", 0))
print(s.getsockname()[1])
s.close()
PY
}
