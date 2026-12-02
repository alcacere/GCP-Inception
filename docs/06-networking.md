# 06 · Networking

The original stack had one Docker bridge network and two published ports. On GCP the
equivalent is a **VPC** that the data tier lives in, with no public addresses, plus
a load balancer that is the only way in.

```
VPC "inception" (custom mode, global)
├── subnet run-egress   10.10.0.0/24  europe-west1   ← Cloud Run Direct VPC egress
├── private service access range 10.20.0.0/16        ← peered to Google's producer network
│     ├── Cloud SQL (private IP)
│     └── Memorystore (optional)
├── subnet gke          10.30.0.0/22  europe-west1   ← Phase 3: private nodes
│     ├── pods          10.40.0.0/16  (secondary range)
│     └── services      10.50.0.0/20  (secondary range)
├── Cloud Router + Cloud NAT                          ← Phase 3: outbound internet for private nodes
└── firewall: implied deny ingress; GKE adds only the load balancer health checks
```

---

## VPC networks and subnets

**What it is.** A GCP VPC is **global**. Its **subnets are regional**. In *auto mode*
a subnet is created in every region automatically. In **custom mode** you choose
exactly which subnets exist and their CIDR ranges.

**Why custom mode.** Predictable addressing, no unused subnets in other regions, and
it is what production networks use. The `default` network, which has permissive
firewall rules, is deleted in bootstrap.

**Planned addressing**

| Range | Purpose |
|---|---|
| `10.10.0.0/24` | `run-egress` subnet (Cloud Run instances take IPs from it with Direct VPC egress) |
| `10.20.0.0/16` | Allocated range for private service access (Cloud SQL, Memorystore) |
| `10.30.0.0/22` | `gke` subnet for cluster nodes (Phase 3) |
| `10.40.0.0/16`, `10.50.0.0/20` | Secondary ranges for Pods and Services (Phase 3) |

**References**
- VPC overview: <https://cloud.google.com/vpc/docs/vpc>
- Subnets: <https://cloud.google.com/vpc/docs/subnets>

---

## Firewall rules

**What it is.** VPC firewall rules are **stateful**. They are applied per instance and
select targets by **network tag** or **service account**. Every VPC has an implied
*deny all ingress* and *allow all egress*.

**How this project will implement it.** The main platform needs **no ingress rules**. The
load balancer reaches Cloud Run through a serverless NEG, not through the VPC, so the
implied deny stays untouched. In Phase 3 the GKE Gateway controller creates the rules for
Google's load balancer and health check ranges. Inside the cluster, **NetworkPolicy**
does the same job: deny by default, then allow only the load balancer to reach NGINX.

**References**
- VPC firewall rules: <https://cloud.google.com/firewall/docs/firewalls>
- Health check source ranges: <https://cloud.google.com/load-balancing/docs/health-check-concepts#ip-ranges>
- GKE network policies: <https://cloud.google.com/kubernetes-engine/docs/how-to/network-policy>

---

## Cloud NAT (Phase 3)

**What it is.** Lets resources **without external IPs** open outbound connections
without accepting inbound ones. It is a managed, software-defined service configured on
a Cloud Router, not a VM.

**Why here.** GKE nodes are private, so Pods need NAT to reach the public internet (for
example the WordPress.org API). Cloud Run doesn't need it, because only private ranges go
through the VPC. NAT is created and destroyed with the cluster.

**References**
- Cloud NAT overview: <https://cloud.google.com/nat/docs/overview>

---

## GKE networking (Phase 3)

**What it is.** In a **VPC-native** cluster, Pods and Services get IPs from secondary
ranges of the subnet, so a Pod can reach Cloud SQL's private IP directly. The **Gateway
API** is the successor to Ingress: a `Gateway` describes the load balancer and an
`HTTPRoute` sends traffic to a Service.

**How this project will implement it.** Autopilot clusters are always VPC-native. The
control plane is reached through its DNS-based endpoint, which is protected by IAM, so
Cloud Deploy can reach it without opening an IP range (to validate in Phase 3).

**References**
- VPC-native clusters: <https://cloud.google.com/kubernetes-engine/docs/concepts/alias-ips>
- Gateway API on GKE: <https://cloud.google.com/kubernetes-engine/docs/concepts/gateway-api>

---

## Private service access (Cloud SQL and Memorystore)

**What it is.** Managed services such as Cloud SQL run in a Google-owned **producer
VPC**. Private service access reserves a range in *my* VPC and creates a **VPC
peering** to the producer network, so the instance gets a private IP from my range.

```
my VPC (10.20.0.0/16 allocated) ◄──VPC peering (servicenetworking)──► Google producer VPC
                                                                       └── Cloud SQL 10.20.0.3
```

**How this project will implement it.** `google_compute_global_address` (purpose
`VPC_PEERING`) + `google_service_networking_connection`, then the Cloud SQL instance
with `ipv4_enabled = false` and `private_network = <vpc>`.

**Newer alternative to know about.** Private Service Connect (PSC) for Cloud SQL
avoids peering (and its non-transitive routing limits). It is mentioned in the
roadmap. Private service access is used first because it is still the most common
pattern.

**References**
- Private services access: <https://cloud.google.com/vpc/docs/private-services-access>
- Cloud SQL private IP: <https://cloud.google.com/sql/docs/mysql/private-ip>
- Private Service Connect for Cloud SQL: <https://cloud.google.com/sql/docs/mysql/about-private-service-connect>

---

## Cloud Run → VPC: Direct VPC egress

**What it is.** Cloud Run instances don't live in my VPC by default. **Direct VPC
egress** gives each instance an IP in a chosen subnet, so it can reach private IPs
such as Cloud SQL. It replaces the older *Serverless VPC Access connector*, which ran
on VMs you paid for.

**Setting used:** `egress = PRIVATE_RANGES_ONLY`. Traffic to private IPs goes through
the VPC, and everything else uses Cloud Run's normal internet path.

**References**
- Direct VPC egress: <https://cloud.google.com/run/docs/configuring/vpc-direct-vpc>
- Compare with connectors: <https://cloud.google.com/run/docs/configuring/connecting-vpc>

---

## Cloud DNS

**What it is.** Managed authoritative DNS. A **public zone** for the domain holds the
`A` record pointing at the load balancer IP. The domain registrar's NS records are
set to the zone's name servers.

**Records.** The apex name and `preview` point at the main load balancer. `gke` points at
the Gateway and exists only while the cluster does.

**References**
- Cloud DNS overview: <https://cloud.google.com/dns/docs/overview>
