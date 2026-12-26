#!/bin/bash
# vLinuxPC-A2: eth1 and eth2 bonded to leaves A9 and A10
# Run with: sudo bash vLinuxPC-A2.sh
# These settings are lost on reboot. eth1 and eth2 only: the management port is not touched.
modprobe bonding
ip link del bond0 2>/dev/null
ip addr flush dev eth1
ip addr flush dev eth2
ip link add bond0 type bond mode balance-xor miimon 100
ip link set eth1 down
ip link set eth2 down
ip link set eth1 master bond0
ip link set eth2 master bond0
ip link set bond0 up
ip addr add 31.0.0.102/24 dev bond0
ip -br addr show bond0
