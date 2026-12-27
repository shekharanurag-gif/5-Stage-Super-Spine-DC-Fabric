# EVPN-VXLAN Data Centre Fabric Ansible Automation

**A three-tier Clos fabric on Juniper vEX, from the first IP address to multihomed servers.**<br>
Addressing and underlay automated with Ansible, and tested before the overlay went on top.

![Junos](https://img.shields.io/badge/Junos-vEX-84B135?style=for-the-badge&logo=junipernetworks&logoColor=white)
![Ansible](https://img.shields.io/badge/Ansible-Automated-EE0000?style=for-the-badge&logo=ansible&logoColor=white)
![BGP](https://img.shields.io/badge/BGP-eBGP%20%2B%20iBGP-0A7EA4?style=for-the-badge)
![EVPN](https://img.shields.io/badge/EVPN-VXLAN-F5A623?style=for-the-badge)
![Multihoming](https://img.shields.io/badge/ESI-All--Active-8E5BD0?style=for-the-badge)

<div align="center">

<img src="assets/hero.jpg" alt="EVPN-VXLAN fabric: ten switches in three tiers with two servers" width="100%">
<img width="1249" height="766" alt="image" src="https://github.com/user-attachments/assets/2448832f-3ee7-4951-9773-d9e9160dd676" />

| **10** | **16** | **16** | **6** | **4** |
|:---:|:---:|:---:|:---:|:---:|
| switches | fabric links | eBGP sessions | iBGP EVPN sessions | multihoming leaves |

[Architecture](#architecture) · [How it works](#how-it-works) · [Automation](#automation) · [Problems solved](#problems-solved) · [Run it](#run-it)

</div>

---

## Why this project

Two servers sit on opposite sides of a routed network, but need to behave as if they share one switch.

This fabric solves that the way modern data centres do: **a simple routed core, with the network the servers see built on top of it.** The core switches never need to know a server exists.

<div align="center">
<img src="assets/fabric.gif" alt="Animated view of traffic crossing the fabric" width="85%">
</div>

## Architecture

```mermaid
flowchart TB
    subgraph SS["Super spines"]
        A1["A1<br/>AS 65001"]
        A2["A2<br/>AS 65002"]
    end
    subgraph SP["Spines"]
        A4["A4<br/>AS 65004"]
        A3["A3<br/>AS 65003"]
        A5["A5<br/>AS 65005"]
        A6["A6<br/>AS 65006"]
    end
    subgraph LF["Leaves: VTEP + gateway"]
        A7["A7<br/>AS 65007"]
        A8["A8<br/>AS 65008"]
        A9["A9<br/>AS 65009"]
        A10["A10<br/>AS 65010"]
    end
    A1 --- A4 & A3 & A5 & A6
    A2 --- A4 & A3 & A5 & A6
    A4 --- A7 & A8
    A3 --- A7 & A8
    A5 --- A9 & A10
    A6 --- A9 & A10
    A7 & A8 === S1(["Server 1<br/>ESI 00:01:01:…"])
    A9 & A10 === S2(["Server 2<br/>ESI 00:02:02:…"])

    classDef ss fill:#0A7EA4,stroke:#5CC8F0,color:#fff
    classDef sp fill:#155E8A,stroke:#5CC8F0,color:#fff
    classDef lf fill:#5B3A8C,stroke:#CC85FF,color:#fff
    classDef sv fill:#1E7A4B,stroke:#6EEBA1,color:#fff
    class A1,A2 ss
    class A3,A4,A5,A6 sp
    class A7,A8,A9,A10 lf
    class S1,S2 sv
```

| Layer | Design | Why |
|---|---|---|
| **Addressing** | Loopback `10.255.0.N/32`, links `10.1.N.x/31` | The address tells you which switch you're looking at |
| **Underlay** | eBGP, one AS per switch | Loop protection from the AS path, with no IGP to run |
| **Overlay** | iBGP EVPN, AS 9000, full mesh of leaves | Six sessions, so no route reflector is needed at this size |
| **Data plane** | VXLAN, VLAN 10 to VNI 10010 | Layer 2 between leaves, over a routed core |
| **Gateway** | Same virtual IP and MAC on all four leaves | The gateway is always one hop away |
| **Multihoming** | ESI, all-active | Each server uses two leaves, and can lose either |

## How it works

### 1. The underlay finds the switches

<img src="assets/underlay.jpg" alt="Loopbacks reachable over the eBGP underlay" width="100%">

Each switch runs eBGP with every switch it's cabled to. One export policy shares **only the loopbacks**, so routing tables stay small and link addresses stay local.

### 2. The overlay finds the servers

<img src="assets/overlay.jpg" alt="Full mesh of six iBGP EVPN sessions between the leaves" width="100%">

The leaves peer loopback to loopback and exchange EVPN routes: which MAC addresses, VNIs and Ethernet segments are behind each leaf.

### 3. VXLAN carries the traffic

<img src="assets/packet.jpg" alt="A frame wrapped in VXLAN, UDP, IP and Ethernet headers, 50 bytes in total" width="100%">

The ingress leaf wraps the original frame in 50 bytes of headers. The spines route on the outer IP only, and the egress leaf unwraps it untouched.

## Automation

One inventory describes the whole fabric. The playbooks turn it into configuration, then test it.

| Playbook | What it does |
|---|---|
| [`fabric.yml`](playbooks/fabric.yml) | Sets every loopback and link address from one template |
| [`ping.yml`](playbooks/ping.yml) | Tests all 16 links |
| [`bgp.yml`](playbooks/bgp.yml) | Builds the eBGP underlay and its export policy |
| [`ping-lo0.yml`](playbooks/ping-lo0.yml) | Tests every loopback from every switch: 90 paths |

- **Safe:** `--check` shows the exact diff, and commits nothing
- **Repeatable:** a second run makes no changes
- **No stored passwords:** credentials are asked for at run time

The overlay, VXLAN and multihoming were configured on the CLI. The per-leaf configuration is in [`configs/`](configs).

## Problems solved

| Symptom | Root cause | Fix |
|---|---|---|
| Loopback ping failed although BGP was up | The ping left from a link IP that the far end had no route back to | Sourced it from the loopback, and built that into the test playbook |
| Commits failed with `RpcTimeoutError` | Virtual switches took longer than the 10-second limit | Raised the NETCONF timeout to 300 seconds |
| Server bundle stayed down | The bond showed two aggregator IDs, so LACP was getting no answer. Most likely filtered by the virtual lab | Moved both ends to a static bundle and kept ESI multihoming |

## Run it

**You need:** Python 3.10+, ten Junos switches cabled as above, and `set system services netconf ssh` on each.

```bash
python3 -m venv venv && source venv/bin/activate
pip install "ansible-core>=2.17" junos-eznc jxmlease looseversion jsnapy xmltodict
ansible-galaxy collection install juniper.device

cd playbooks                                  # set your management IPs in hosts.ini
ansible-playbook -i hosts.ini fabric.yml --check   # preview
ansible-playbook -i hosts.ini fabric.yml           # addresses
ansible-playbook -i hosts.ini ping.yml             # test the links
ansible-playbook -i hosts.ini bgp.yml              # underlay
ansible-playbook -i hosts.ini ping-lo0.yml         # test the loopbacks
```

Then load the matching file from [`configs/`](configs) on each leaf.

> [!NOTE]
> The server subnet, `31.0.0.0/24`, is public address space used inside a closed lab. Use a private range anywhere else.

## What's next

- [ ] Automate the overlay with Ansible
- [ ] ECMP across all spine paths
- [ ] Larger MTU on the fabric links
- [ ] Route reflectors on the super spines
- [ ] Automated pre- and post-change checks

---

<div align="center">

### Skills demonstrated

`Data centre design` · `BGP` · `EVPN-VXLAN` · `Junos` · `Ansible` · `NETCONF` · `ESI multihoming` · `Linux networking` · `Troubleshooting`

**ANURAG SHEKHAR** · [LinkedIn](www.linkedin.com/in/anurag2235) · [Email](shekharanurag2235@gmail.com)

</div>
