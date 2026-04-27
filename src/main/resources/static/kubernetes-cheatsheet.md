# ☸ Kubernetes Cheatsheet
> Complete command reference with explanations — for DevOps engineers and developers.

---

## Table of Contents
1. [Core Concepts](#1-core-concepts)
2. [Context & Cluster](#2-context--cluster)
3. [Namespaces](#3-namespaces)
4. [Workloads — Pods & Deployments](#4-workloads--pods--deployments)
5. [Networking — Services & Ingress](#5-networking--services--ingress)
6. [ConfigMaps & Secrets](#6-configmaps--secrets)
7. [Scaling & Rolling Updates](#7-scaling--rolling-updates)
8. [Debug & Inspect](#8-debug--inspect)
9. [YAML Manifest Templates](#9-yaml-manifest-templates)

---

## 1. Core Concepts

### The Control Plane (the brain)
| Component | Role |
|---|---|
| `kube-apiserver` | Front door — every `kubectl` command goes here first |
| `etcd` | Database — stores ALL cluster state. If this dies, the cluster has amnesia |
| `kube-scheduler` | Picks which node runs each pod based on resources and constraints |
| `controller-manager` | Constantly checks actual vs desired state and fixes any gap |

> 🏥 **Analogy**: Hospital administration — makes decisions, tracks patients, assigns staff. Never treats patients directly.

### Worker Nodes (the muscles)
| Component | Role |
|---|---|
| `kubelet` | Node agent — watches for pod assignments and starts/stops containers |
| `kube-proxy` | Maintains network rules so Services route to the right pods |
| Container Runtime | Pulls images and runs containers (usually `containerd`) |

### Pod — The Smallest Unit
- Wraps one or more containers sharing the **same IP, localhost, and storage volumes**
- Pods are **ephemeral** — they die and get new IPs on restart. Never hardcode a pod IP
- Multi-container pods use the **sidecar pattern** — main app + log agent, proxy, etc.

> 🏠 **Analogy**: An apartment. Roommates (containers) share the same address (IP). If the building burns, everyone moves.

### Declarative Model
Kubernetes uses **desired state**. You declare what you want; K8s figures out how to make it happen and keeps it true forever.

```
# Imperative: "Go to node 2, start container, open port 80..."
# Declarative:
replicas: 3   # K8s makes this true and keeps it true
```

> 🌡️ **Analogy**: A thermostat. You set 72°F. It doesn't care how — it just keeps acting until reality matches.

### Object Hierarchy
```
Deployment
  └── ReplicaSet (v1 — kept for rollback)
  └── ReplicaSet (v2 — active)
        ├── Pod
        ├── Pod
        └── Pod
```

**Labels & Selectors**: Labels are `key:value` tags. Selectors find objects by labels. This is how a Service finds Pods. If selector ≠ pod labels → nothing works. Most common beginner mistake.

---

## 2. Context & Cluster

> 📱 **Analogy**: A context is like a SIM card. Switching context = switching which cluster all kubectl commands go to.

```bash
# List all contexts (clusters you have credentials for)
kubectl config get-contexts
# * marks your current active context

# Switch to a different cluster
kubectl config use-context minikube
kubectl config current-context         # confirm which is active

# Set default namespace for current context (saves typing -n every time)
kubectl config set-context --current --namespace=production

# View kubeconfig details
kubectl config view --minify           # current context only
kubectl config view                    # full config

# Rename a context (cloud providers give ugly names)
kubectl config rename-context arn:aws:eks:us-east-1:123:cluster/prod prod

# Cluster health
kubectl cluster-info
kubectl get nodes
kubectl get nodes -o wide              # shows IPs, OS, kernel version

# Cloud providers add contexts automatically:
aws eks update-kubeconfig --name my-cluster --region us-east-1
gcloud container clusters get-credentials my-cluster --zone us-central1-a
```

> **Pro tip**: Install **kubectx** for faster switching: `kubectx prod` → switch cluster, `kubens production` → switch namespace.

---

## 3. Namespaces

> 🏢 **Analogy**: Floors of an office building. Finance on Floor 1, Engineering on Floor 2. Different rules (RBAC, quotas) per floor.

```bash
# List all namespaces
kubectl get namespaces
kubectl get ns                         # shorthand

# Create and delete
kubectl create namespace production
kubectl delete namespace staging       # ⚠️ deletes EVERYTHING inside!

# Work within a namespace
kubectl get pods -n production
kubectl get pods -A                    # ALL namespaces
kubectl get all -n production          # all resources in namespace
kubectl apply -f deploy.yml -n production
```

### Default Namespaces
| Namespace | Purpose |
|---|---|
| `default` | Where resources go without a specified namespace |
| `kube-system` | K8s system components — CoreDNS, kube-proxy, scheduler |
| `kube-public` | Readable by all users. Contains cluster info |
| `kube-node-lease` | Node heartbeat objects for detecting node failures |

---

## 4. Workloads — Pods & Deployments

### Pod Commands
```bash
# Quick one-off pod
kubectl run my-pod --image=nginx:1.21

# Shell in a temp pod (auto-deletes on exit)
kubectl run tmp --image=busybox -it --rm --restart=Never -- sh

# Apply from YAML (preferred for real apps)
kubectl apply -f pod.yml

# List pods
kubectl get pods -n production
kubectl get pods -o wide               # show node & IP
kubectl get pods -w                    # watch live (Ctrl+C to stop)
kubectl get pods -l app=my-app         # filter by label
```

### Pod Status Reference
| Status | Meaning & Fix |
|---|---|
| `Pending` | No node has capacity. Run `kubectl describe pod` |
| `ContainerCreating` | Pulling image and starting. Wait 30-60s |
| `Running 1/1` | All containers running and ready ✓ |
| `CrashLoopBackOff` | Keeps crashing. Run `kubectl logs --previous` |
| `ImagePullBackOff` | Can't pull image. Check name, credentials, registry |
| `OOMKilled` | Exceeded memory limit. Increase `resources.limits.memory` |
| `Terminating (stuck)` | Force: `kubectl delete pod --grace-period=0 --force` |

### Deployment Commands
```bash
# Create or update from YAML
kubectl apply -f deployment.yml

# List and inspect
kubectl get deployments -n production
kubectl describe deployment my-app -n production

# Generate YAML template (great for learning)
kubectl create deployment my-app --image=nginx --dry-run=client -o yaml

# Delete
kubectl delete deployment my-app -n production
```

### Workload Types
| Kind | When to Use | Key Behaviour |
|---|---|---|
| `Deployment` | Stateless apps (APIs, web servers) | Pods are interchangeable. Random names. Best for 99% of apps |
| `StatefulSet` | Databases, Kafka, Elasticsearch | Stable names (pod-0, pod-1). Each gets its own PVC. Created in order |
| `DaemonSet` | Log collectors, monitoring agents | Exactly ONE pod per node. Auto-runs on new nodes |
| `Job` | One-off tasks (DB migration) | Runs to completion. Retries on failure |
| `CronJob` | Scheduled tasks (nightly backup) | Creates Jobs on a cron schedule: `"0 2 * * *"` |

---

## 5. Networking — Services & Ingress

> 📮 **Analogy**: A Service is a Post Office Box. Your house (pod) might move (new IP on restart), but your PO Box number (ClusterIP) never changes.

### Service Types
| Type | Accessible From | Use Case |
|---|---|---|
| `ClusterIP` | Inside cluster only | Default. Pod-to-pod communication |
| `NodePort` | Node IP:port (30000-32767) | Dev/testing, minikube |
| `LoadBalancer` | Internet via cloud LB | Production. Provisions AWS ELB / GCP LB |
| `ExternalName` | External DNS | Maps K8s name to external DNS |

### Service Commands
```bash
kubectl get svc -n production
kubectl get svc -n production          # shorthand
kubectl describe svc my-service        # Endpoints: shows actual pod IPs!
kubectl apply -f service.yml
kubectl delete svc my-service
```

### Port-Forward (local dev)
```bash
# Forward local port → service port (keep terminal open!)
kubectl port-forward svc/my-service 8080:80
# Open http://localhost:8080 in browser

# Forward to a pod directly
kubectl port-forward pod/my-pod 8080:80 -n production
```

### Cluster DNS
```bash
# From any pod in the same namespace (shorthand):
curl http://backend-service

# Cross-namespace (full DNS format):
curl http://backend-service.production.svc.cluster.local

# Test DNS from inside a pod:
kubectl exec -it my-pod -- nslookup backend-service
```

### Ingress
```bash
kubectl get ingress -n production
kubectl describe ingress my-ingress -n production

# Enable ingress on minikube:
minikube addons enable ingress
minikube ip                            # add to /etc/hosts for host-based routing
```

> 🏨 **Analogy**: Hotel concierge — one entrance, routes guests to the right floor based on what they need.

---

## 6. ConfigMaps & Secrets

> 📋 **ConfigMap** = public whiteboard (non-sensitive). 🔐 **Secret** = locked safe (sensitive).

### ConfigMap Commands
```bash
kubectl get configmap -n production
kubectl get cm                         # shorthand
kubectl describe cm app-config

# Create from literals
kubectl create configmap app-config --from-literal=LOG_LEVEL=info

# Create from .env file
kubectl create configmap app-config --from-env-file=.env

# Edit live (takes effect on pod restart)
kubectl edit configmap app-config -n production
```

### Secret Commands
```bash
kubectl get secrets -n production
kubectl describe secret db-secret      # shows keys, NOT values!

# Create
kubectl create secret generic db-secret \
  --from-literal=DB_PASSWORD=mypassword \
  --from-literal=API_KEY=abc123

# Decode a value (base64 is NOT encryption)
kubectl get secret db-secret -o jsonpath='{.data.DB_PASSWORD}' | base64 --decode
```

### Injection into Pods
```yaml
# Load ALL keys from ConfigMap + Secret as env vars:
envFrom:
- configMapRef:
    name: app-config
- secretRef:
    name: db-secret

# Downward API — inject pod's own metadata:
env:
- name: POD_NAME
  valueFrom:
    fieldRef:
      fieldPath: metadata.name    # K8s injects pod's own name at runtime
```

> **Spring Boot tip**: Env var `APP_NAME` → automatically mapped to `app.name` property (Relaxed Binding). No code change needed.

---

## 7. Scaling & Rolling Updates

### Manual Scaling
```bash
kubectl scale deployment my-app --replicas=5 -n production
kubectl get pods -w                    # watch pods spin up
```

### Horizontal Pod Autoscaler (HPA)
```bash
# Create HPA — scale when CPU > 70%
kubectl autoscale deployment my-app --min=2 --max=20 --cpu-percent=70

kubectl get hpa
kubectl describe hpa my-app

# Requires metrics-server:
minikube addons enable metrics-server
```

### Rolling Update
```bash
# Update the image (triggers rolling update automatically)
kubectl set image deployment/my-app container-name=my-app:v2

# Or edit YAML and apply
kubectl apply -f deployment.yml

# Watch rollout progress
kubectl rollout status deployment/my-app
kubectl get pods -w
```

### Rollback
```bash
# Rollback to previous version (instant!)
kubectl rollout undo deployment/my-app

# View rollout history
kubectl rollout history deployment/my-app

# Rollback to a specific revision
kubectl rollout undo deployment/my-app --to-revision=2

# Restart all pods (picks up new ConfigMap values)
kubectl rollout restart deployment/my-app
```

---

## 8. Debug & Inspect

### Debugging Workflow (in order)
```bash
# Step 1 — Overview
kubectl get pods -n production
kubectl get events -n production --sort-by=.metadata.creationTimestamp

# Step 2 — Describe (scroll to Events: at the bottom!)
kubectl describe pod my-pod -n production

# Step 3 — Logs
kubectl logs my-pod -f                 # stream live
kubectl logs my-pod --previous         # ← logs from CRASHED container!
kubectl logs -l app=my-app --prefix    # all pods by label
kubectl logs my-pod --since=5m
kubectl logs my-pod --tail=100

# Step 4 — Get inside the container
kubectl exec -it my-pod -- /bin/sh
kubectl exec my-pod -- env             # list env vars
kubectl exec my-pod -- cat /etc/config.json

# Step 5 — Resource usage (requires metrics-server)
kubectl top pods -n production
kubectl top nodes
```

### Output Formats
```bash
kubectl get pod my-pod -o yaml         # full YAML
kubectl get pod my-pod -o json         # full JSON
kubectl get pod my-pod -o jsonpath='{.status.podIP}'
kubectl get pods -o custom-columns=NAME:.metadata.name,STATUS:.status.phase
```

### Common Errors & Fixes
| Error | Cause | Fix |
|---|---|---|
| `ImagePullBackOff` | Can't pull image | Check name typo, registry credentials, `imagePullPolicy: Never` for minikube |
| `CrashLoopBackOff` | App crashes on start | Run `kubectl logs --previous` for crash reason |
| `Pending` | No node has capacity | Run `kubectl describe pod` → check Events |
| `OOMKilled` | Exceeded memory limit | Increase `resources.limits.memory` |
| `0/1 Ready` | Readiness probe failing | Wait for `initialDelaySeconds`, check probe path |
| `kind: pod` error | Lowercase kind | Must be `kind: Pod` — K8s is case-sensitive! |
| Empty `Endpoints:` on Service | Selector mismatch | `selector` in Service must match pod labels exactly |

---

## 9. YAML Manifest Templates

### Deployment
```yaml
apiVersion: apps/v1         # Deployments live in apps/v1 (not v1)
kind: Deployment
metadata:
  name: my-app
  namespace: production     # always set explicitly
  labels:
    app: my-app
spec:
  replicas: 3               # how many pod copies to keep alive
  selector:
    matchLabels:
      app: my-app           # MUST match template.metadata.labels below
  strategy:
    type: RollingUpdate
    rollingUpdate:
      maxSurge: 1           # allow 1 extra pod during update
      maxUnavailable: 0     # never go below desired replicas (zero downtime)
  template:
    metadata:
      labels:
        app: my-app         # ← must match selector.matchLabels!
    spec:
      containers:
      - name: my-app
        image: my-app:v1
        imagePullPolicy: Never    # minikube only — remove in production
        ports:
        - containerPort: 8080     # informational only (app must actually listen)
        envFrom:
        - configMapRef:
            name: app-config      # all ConfigMap keys become env vars
        - secretRef:
            name: app-secret      # all Secret keys become env vars
        resources:                # ALWAYS set both requests and limits
          requests:
            memory: "128Mi"
            cpu: "250m"           # 250 millicores = 0.25 CPU core
          limits:
            memory: "512Mi"       # OOMKilled if exceeded
            cpu: "500m"           # throttled if exceeded
        livenessProbe:            # fail = restart container
          httpGet:
            path: /healthz
            port: 8080
          initialDelaySeconds: 30
          periodSeconds: 15
          failureThreshold: 3
        readinessProbe:           # fail = removed from load balancer (not restarted)
          httpGet:
            path: /ready
            port: 8080
          initialDelaySeconds: 15
          periodSeconds: 10
          failureThreshold: 3
```

### Service (NodePort for minikube)
```yaml
apiVersion: v1
kind: Service
metadata:
  name: my-service
  namespace: production
spec:
  selector:
    app: my-app             # routes traffic to pods with this label
  type: NodePort
  ports:
  - port: 80               # Service port (inside cluster)
    targetPort: 8080        # container's actual listening port
    nodePort: 30080         # external port on node (30000-32767)
    protocol: TCP
```

### ConfigMap
```yaml
apiVersion: v1
kind: ConfigMap
metadata:
  name: app-config
  namespace: production
data:
  LOG_LEVEL: "info"
  APP_NAME: "My App"
  APP_ENVIRONMENT: "production"
  DB_HOST: "postgres-service"
```

### Secret
```yaml
apiVersion: v1
kind: Secret
metadata:
  name: app-secret
  namespace: production
type: Opaque
stringData:                 # K8s base64-encodes these automatically
  DB_PASSWORD: "s3cr3t"
  API_KEY: "abc-xyz-123"
  ADMIN_USERNAME: "admin"
```

### Namespace
```yaml
apiVersion: v1
kind: Namespace
metadata:
  name: production
  labels:
    env: production
    managed-by: k8s-demo
```

### Ingress
```yaml
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: my-ingress
  namespace: production
  annotations:
    nginx.ingress.kubernetes.io/rewrite-target: /
spec:
  rules:
  - host: api.myapp.com
    http:
      paths:
      - path: /users
        pathType: Prefix
        backend:
          service:
            name: users-service
            port:
              number: 80
      - path: /orders
        pathType: Prefix
        backend:
          service:
            name: orders-service
            port:
              number: 80
```

### HorizontalPodAutoscaler
```yaml
apiVersion: autoscaling/v2
kind: HorizontalPodAutoscaler
metadata:
  name: my-app-hpa
  namespace: production
spec:
  scaleTargetRef:
    apiVersion: apps/v1
    kind: Deployment
    name: my-app
  minReplicas: 2
  maxReplicas: 20
  metrics:
  - type: Resource
    resource:
      name: cpu
      target:
        type: Utilization
        averageUtilization: 70   # scale up when avg CPU > 70%
```

---

## Quick Reference Card

### Most-Used Commands
```bash
kubectl config get-contexts                        # list clusters
kubectl config use-context minikube               # switch cluster
kubectl config set-context --current --namespace=X # set default ns
kubectl get all -n production                     # everything in namespace
kubectl apply -f k8s/                            # apply all files in folder
kubectl delete -f k8s/                           # delete all from files
kubectl get pods -n X -w                          # watch live
kubectl describe pod <name> -n X                  # deep dive + events
kubectl logs <pod> --previous                     # crashed container logs
kubectl exec -it <pod> -- sh                      # get shell inside
kubectl scale deployment X --replicas=4           # scale
kubectl rollout undo deployment/X                  # rollback
kubectl rollout restart deployment/X               # restart all pods
```

### minikube Commands
```bash
minikube start --memory=2048 --cpus=2
eval $(minikube docker-env)                        # use minikube's Docker
docker build -t my-app:1.0.0 .                    # build into minikube
minikube service my-service -n production --url   # get service URL
minikube addons enable ingress
minikube addons enable metrics-server
minikube ip
minikube stop
minikube delete
```

---

*Generated by the K8s Student Portal Teaching App — built with Spring Boot + Thymeleaf + H2 + Kubernetes*
