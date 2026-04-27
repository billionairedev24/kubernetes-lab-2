# ☸ Kubernetes Deployment — Student Teaching Guide
# ═══════════════════════════════════════════════════════════════════════
# Complete step-by-step guide to deploy the Student Portal app to minikube
# Every command is explained. Every concept is given a real-world analogy.
# ═══════════════════════════════════════════════════════════════════════


# ┌─────────────────────────────────────────────────────────────────────┐
# │  WHAT WE ARE BUILDING                                               │
# └─────────────────────────────────────────────────────────────────────┘
#
#  A Student Portal web app running on a local Kubernetes cluster.
#  The app demonstrates:
#    - Namespace isolation
#    - ConfigMap for non-sensitive config
#    - Secrets for sensitive values (3 env vars)
#    - Deployment with rolling update strategy
#    - Service to expose the app
#    - Liveness + Readiness probes
#    - Pod self-healing
#    - Load balancing (visible via the pod name banner)
#    - K8s Downward API (pod name injected into the app)
#
#  ARCHITECTURE:
#    Browser → minikube NodePort (30080) → Service → Pods (2 replicas)
#                                                      ↓
#                                               ConfigMap + Secret (env vars)
#                                               H2 Database (in-pod volume)


# ┌─────────────────────────────────────────────────────────────────────┐
# │  PREREQUISITES — install these before starting                      │
# └─────────────────────────────────────────────────────────────────────┘

# 1. minikube  — https://minikube.sigs.k8s.io/docs/start/
# 2. kubectl   — https://kubernetes.io/docs/tasks/tools/
# 3. Java 21+  — https://adoptium.net/
# 4. Maven     — https://maven.apache.org/install.html
# 5. Docker    — https://docs.docker.com/get-docker/

# Quick version check:
minikube version    # should be v1.30+
kubectl version --client
java -version       # should be 21+
mvn -version
docker --version


# ┌─────────────────────────────────────────────────────────────────────┐
# │  SECTION 1 — START MINIKUBE                                         │
# └─────────────────────────────────────────────────────────────────────┘
#
# WHAT IS MINIKUBE?
#   minikube creates a single-node Kubernetes cluster on your laptop
#   inside a VM or Docker container. It's a fully functional K8s cluster
#   — perfect for learning and development.
#
# ANALOGY:
#   minikube is like renting a small practice studio to rehearse before
#   performing on a real stage (production cluster).

# Start the cluster (first run downloads ~500MB, takes 2-3 minutes)
minikube start --memory=2048 --cpus=2

# ─ What just happened? ───────────────────────────────────────────────
# minikube created a VM/container and installed:
#   - kube-apiserver    (the brain — all commands go through here)
#   - etcd              (the database storing all cluster state)
#   - kube-scheduler    (decides which node runs each pod)
#   - kube-controller-manager (keeps desired state = actual state)
#   - kubelet           (runs pods on the node)
#   - kube-proxy        (handles pod networking)
#   - CoreDNS           (DNS for service discovery)

# Verify the cluster is healthy
kubectl cluster-info
# Expected: "Kubernetes control plane is running at https://..."

# See the single node minikube created
kubectl get nodes
# Expected:
#   NAME       STATUS   ROLES           AGE   VERSION
#   minikube   Ready    control-plane   1m    v1.28.x


# ┌─────────────────────────────────────────────────────────────────────┐
# │  SECTION 2 — UNDERSTAND CONTEXTS                                    │
# └─────────────────────────────────────────────────────────────────────┘
#
# WHAT IS A CONTEXT?
#   A context is a saved combination of:
#     - cluster  (which K8s cluster to talk to)
#     - user     (which credentials to use)
#     - namespace (which namespace to default to)
#
#   Stored in ~/.kube/config
#
# WHY DOES THIS MATTER?
#   In real work you manage multiple clusters: local, staging, production.
#   Switching context = switching which cluster kubectl talks to.
#   Getting this wrong can mean accidentally running a command on production!
#
# ANALOGY:
#   A context is like switching your phone's SIM card. One SIM connects
#   to your personal network, another to your work network. Every call
#   (kubectl command) uses whichever SIM is currently active.

# See all contexts (clusters) you have configured
kubectl config get-contexts
# The * marks the CURRENT active context
# Expected after minikube start:
#   CURRENT   NAME       CLUSTER    AUTHINFO   NAMESPACE
#   *         minikube   minikube   minikube   default

# Switch to the minikube context (it's already active, but this is the command)
kubectl config use-context minikube
# Output: Switched to context "minikube"

# See which context is currently active
kubectl config current-context
# Output: minikube

# See the full config details
kubectl config view --minify
# Shows: cluster URL, current namespace, user credentials

# ─ TEACHING POINT ────────────────────────────────────────────────────
# ALWAYS check your context before running destructive commands!
# Production disasters happen because engineers run commands while
# still pointed at the wrong cluster.
# Some teams install tools like kubectx for faster, safer switching.


# ┌─────────────────────────────────────────────────────────────────────┐
# │  SECTION 3 — BUILD THE DOCKER IMAGE INSIDE MINIKUBE                │
# └─────────────────────────────────────────────────────────────────────┘
#
# WHY BUILD INSIDE MINIKUBE?
#   minikube has its OWN Docker daemon, separate from your laptop's Docker.
#   If you build the image on your laptop, minikube can't see it.
#   By pointing your terminal at minikube's Docker daemon, the image
#   is built where Kubernetes can actually find it.
#
#   This is why our Deployment has imagePullPolicy: Never
#   — no registry needed! K8s just uses the locally available image.
#
# ANALOGY:
#   It's like baking a cake in your own kitchen (laptop Docker) vs
#   baking it in the restaurant's kitchen (minikube Docker).
#   The restaurant can only serve what's in ITS kitchen.

# Step 1: Point your shell at minikube's Docker daemon
eval $(minikube docker-env)

# Verify — you now see minikube's images, not your laptop's
docker images
# You'll see k8s.gcr.io/* images — minikube's own system images

# Step 2: Build our app image (run from the project root directory)
# The . at the end means "use the Dockerfile in the current directory"
docker build -t student-portal:1.0.0 .

# This takes 3-5 minutes on first run (downloads base images + Maven deps)
# Subsequent builds are MUCH faster due to Docker layer caching

# Step 3: Confirm the image was built
docker images | grep student-portal
# Expected:
#   student-portal   1.0.0   abc123def456   2 minutes ago   ~200MB


# ┌─────────────────────────────────────────────────────────────────────┐
# │  SECTION 4 — CREATE THE NAMESPACE                                   │
# └─────────────────────────────────────────────────────────────────────┘
#
# WHY CREATE A NAMESPACE FIRST?
#   All our K8s resources (ConfigMap, Secret, Deployment, Service) must
#   live in the SAME namespace. The namespace must exist before anything else.
#   Creating it first means every subsequent kubectl apply works correctly.
#
# ANALOGY:
#   Before moving furniture into a new office (deploying resources),
#   you first need to register the office floor (create the namespace).

# Apply the namespace file
kubectl apply -f k8s/00-namespace.yml
# Output: namespace/student-portal created

# Verify it was created
kubectl get namespaces
# You'll see "student-portal" in the list alongside default, kube-system etc.

# Inspect the namespace details
kubectl describe namespace student-portal

# ─ SET DEFAULT NAMESPACE FOR THIS SESSION ─────────────────────────────
# Instead of typing -n student-portal on EVERY command, set it as default:
kubectl config set-context --current --namespace=student-portal

# Now these two commands are equivalent:
kubectl get pods              # uses student-portal namespace (default)
kubectl get pods -n student-portal   # explicit (same result)

# Verify the namespace is now the default
kubectl config view --minify | grep namespace
# Output: namespace: student-portal


# ┌─────────────────────────────────────────────────────────────────────┐
# │  SECTION 5 — APPLY THE CONFIGMAP                                    │
# └─────────────────────────────────────────────────────────────────────┘
#
# WHAT IS A CONFIGMAP?
#   A ConfigMap stores non-sensitive configuration as key:value pairs.
#   The values are injected into pods as environment variables at startup.
#   Spring Boot reads env vars automatically and overrides application.properties.
#
# WHY NOT JUST PUT CONFIG IN THE DOCKER IMAGE?
#   If config is baked into the image:
#     - You'd need to rebuild and redeploy for every config change
#     - The same image can't run in dev AND production with different settings
#     - You can't see the config without pulling and inspecting the image
#
# WHY NOT JUST USE application.properties?
#   application.properties is compiled into the JAR.
#   ConfigMaps live outside the image and are managed by K8s operators.
#   This gives proper separation of code and configuration.

# Apply the ConfigMap
kubectl apply -f k8s/01-configmap.yml
# Output: configmap/student-portal-config created

# Verify it was created
kubectl get configmap -n student-portal
# Output:
#   NAME                    DATA   AGE
#   student-portal-config   5      10s

# See all the keys and values
kubectl describe configmap student-portal-config -n student-portal
# Or get the raw YAML:
kubectl get configmap student-portal-config -n student-portal -o yaml


# ┌─────────────────────────────────────────────────────────────────────┐
# │  SECTION 6 — APPLY THE SECRET                                       │
# └─────────────────────────────────────────────────────────────────────┘
#
# WHAT IS A SECRET?
#   Functionally similar to ConfigMap, but designed for sensitive data.
#   Values are base64-encoded (NOT encrypted by default, but can be).
#   Access is controlled by RBAC — only authorised roles can read Secrets.
#   Kubernetes never logs Secret values.
#
# OUR 3 SECRETS:
#   APP_ADMIN_USERNAME  → admin account name
#   APP_ADMIN_PASSWORD  → admin password
#   APP_API_KEY         → external service token
#
# ANALOGY:
#   ConfigMap is a laminated notice board (everyone can read it).
#   Secret is a locked safe (only people with the key/RBAC can read it).

# Apply the Secret
kubectl apply -f k8s/02-secret.yml
# Output: secret/student-portal-secret created

# Verify — notice that describe does NOT show the values!
kubectl get secret -n student-portal
# Output:
#   NAME                    TYPE     DATA   AGE
#   student-portal-secret   Opaque   3      5s

kubectl describe secret student-portal-secret -n student-portal
# Shows keys (APP_ADMIN_USERNAME, APP_ADMIN_PASSWORD, APP_API_KEY)
# but shows only the BYTE COUNT, not the actual values

# To decode a value (base64 is reversible — be careful on production!):
kubectl get secret student-portal-secret -n student-portal \
  -o jsonpath='{.data.APP_ADMIN_USERNAME}' | base64 --decode
# Output: k8s-admin

# ─ TEACHING POINT ────────────────────────────────────────────────────
# In production NEVER commit Secret YAML files to Git!
# Use tools like:
#   - Sealed Secrets (encrypts the Secret YAML, safe to commit)
#   - External Secrets Operator (syncs from AWS Secrets Manager / Vault)
#   - Helm --set with CI/CD pipeline secrets


# ┌─────────────────────────────────────────────────────────────────────┐
# │  SECTION 7 — DEPLOY THE APPLICATION                                 │
# └─────────────────────────────────────────────────────────────────────┘
#
# WHAT HAPPENS WHEN WE APPLY THE DEPLOYMENT?
#
#   1. kubectl sends the YAML to the API Server
#   2. API Server validates and stores it in etcd
#   3. Deployment Controller sees a new desired state (2 replicas)
#   4. Controller creates a ReplicaSet
#   5. ReplicaSet creates 2 Pods
#   6. Scheduler assigns each Pod to the minikube node
#   7. kubelet on that node pulls the image and starts containers
#   8. Probes start checking liveness and readiness
#   9. Once readiness probe passes, pods are added to the Service

kubectl apply -f k8s/03-deployment.yml
# Output: deployment.apps/student-portal-deployment created

# Watch pods come to life (Ctrl+C to stop watching)
kubectl get pods -n student-portal -w
# You'll see status change:
#   NAME                                         READY   STATUS              AGE
#   student-portal-deployment-6d8f9b-abc12       0/1     Pending             0s
#   student-portal-deployment-6d8f9b-abc12       0/1     ContainerCreating   2s
#   student-portal-deployment-6d8f9b-abc12       0/1     Running             8s
#   student-portal-deployment-6d8f9b-abc12       1/1     Running             35s  ← ready!

# The transition 0/1 → 1/1 means the readiness probe passed.
# Only now will the Service send traffic to this pod.

# See all resources at once
kubectl get all -n student-portal
# Shows: pods, service, deployment, replicaset

# Inspect the deployment details (very useful for debugging!)
kubectl describe deployment student-portal-deployment -n student-portal
# Look for: Events section at the bottom — shows what K8s did and when

# See which pods are running and which node they're on
kubectl get pods -n student-portal -o wide
# Output includes the Node column — in minikube it's always "minikube"


# ┌─────────────────────────────────────────────────────────────────────┐
# │  SECTION 8 — EXPOSE WITH A SERVICE                                  │
# └─────────────────────────────────────────────────────────────────────┘

kubectl apply -f k8s/04-service.yml
# Output: service/student-portal-service created

kubectl get service -n student-portal
# Output:
#   NAME                      TYPE       CLUSTER-IP      PORT(S)        AGE
#   student-portal-service    NodePort   10.96.45.123    80:30080/TCP   5s

kubectl describe service student-portal-service -n student-portal
# Look for "Endpoints:" — it shows the actual pod IPs behind this service
# You'll see 2 IPs (one per pod) — this is the load balancer list!


# ┌─────────────────────────────────────────────────────────────────────┐
# │  SECTION 9 — OPEN IN THE BROWSER                                    │
# └─────────────────────────────────────────────────────────────────────┘

# Method 1 (RECOMMENDED): minikube service command
# This gets the URL and opens it in your browser automatically
minikube service student-portal-service -n student-portal --url
# Output: http://192.168.49.2:30080
# Copy and paste this URL into your browser

# Method 2: port-forward (keeps terminal busy — Ctrl+C to stop)
kubectl port-forward service/student-portal-service 8080:80 -n student-portal
# Then open: http://localhost:8080

# ─ WHAT YOU SHOULD SEE IN THE BROWSER ────────────────────────────────
#
#  1. BLACK BANNER at the top showing:
#       pod: student-portal-deployment-xxxxxx-xxxxx   ← Downward API!
#       namespace: student-portal                      ← Downward API!
#       admin: k8s-admin                               ← FROM SECRET!
#       [minikube] badge                               ← FROM CONFIGMAP!
#
#  2. HEADER showing:
#       "Student Portal — K8s Demo ☸"                 ← FROM CONFIGMAP!
#       "Running on Kubernetes! ConfigMap injection…"  ← FROM CONFIGMAP!
#
#  3. TABLE of 8 pre-seeded students
#
#  4. "View K8s Config Info →" button (go to /info page!)


# ┌─────────────────────────────────────────────────────────────────────┐
# │  SECTION 10 — PRACTICALS (hands-on learning exercises)              │
# └─────────────────────────────────────────────────────────────────────┘


# ── PRACTICAL 1: Verify ConfigMap injection ───────────────────────────
#
# The app banner shows "Student Portal — K8s Demo" and "minikube" badge.
# These come from the ConfigMap, NOT from application.properties.
# Let's CHANGE them live and see the update.
#
# Step 1: Edit the ConfigMap
kubectl edit configmap student-portal-config -n student-portal
# Change APP_WELCOME_MESSAGE to something new, save and exit
#
# Step 2: Restart pods to pick up the new config
# (ConfigMaps mounted as env vars require pod restart to take effect)
kubectl rollout restart deployment student-portal-deployment -n student-portal
#
# Step 3: Watch pods restart
kubectl get pods -n student-portal -w
#
# Step 4: Refresh the browser — see the new welcome message!


# ── PRACTICAL 2: Verify Secret injection ──────────────────────────────
#
# Visit the /info page in the browser (click "View K8s Config Info →")
# You will see:
#   - app.admin.username shows "k8s-admin"     ← from Secret
#   - app.admin.password shows "••••••••"      ← MASKED (never exposed)
#   - app.api.key shows "••••••••"             ← MASKED
#
# Now prove the secret is there in K8s:
kubectl get secret student-portal-secret -n student-portal \
  -o jsonpath='{.data.APP_ADMIN_USERNAME}' | base64 --decode
# Output: k8s-admin   ← exact same value shown in the app!


# ── PRACTICAL 3: See the Downward API in action ───────────────────────
#
# The pod name in the black banner changes on every page load
# when traffic is distributed across multiple pods.
#
# Scale to 3 replicas so there are more pod names to see:
kubectl scale deployment student-portal-deployment --replicas=3 -n student-portal
#
# Watch 3 pods running:
kubectl get pods -n student-portal
#
# Now KEEP REFRESHING the browser. Watch the "pod:" value change!
# This is LOAD BALANCING — the Service distributes each request
# to a different pod in round-robin fashion.
# The pod name banner makes it VISIBLE!


# ── PRACTICAL 4: Self-healing ─────────────────────────────────────────
#
# Delete a pod and watch Kubernetes replace it automatically.
# This is the core value proposition of a Deployment.
#
# Step 1: Note the pod names
kubectl get pods -n student-portal
#
# Step 2: Delete one pod (replace with an actual pod name)
kubectl delete pod student-portal-deployment-XXXXXX-XXXXX -n student-portal
#
# Step 3: Immediately run get pods again
kubectl get pods -n student-portal -w
# You'll see:
#   The deleted pod enters Terminating state
#   A NEW pod appears immediately (ReplicaSet controller acts within seconds!)
#   The replacement pod goes: Pending → ContainerCreating → Running
#
# Step 4: The app was never down! Refresh the browser during this — it works.
# The Service only removed the dead pod from its list and routed to the others.


# ── PRACTICAL 5: Liveness probe in action ────────────────────────────
#
# Exec into a pod and check what the probes are checking:
POD=$(kubectl get pods -n student-portal -o jsonpath='{.items[0].metadata.name}')
kubectl exec -it $POD -n student-portal -- wget -qO- http://localhost:8080/actuator/health
# Output: {"status":"UP","components":{"livenessState":{"status":"UP"},...}}
#
# This is exactly what K8s checks every 15 seconds.
# If this returns non-200, K8s restarts the container.
kubectl exec -it $POD -n student-portal -- wget -qO- http://localhost:8080/actuator/health/liveness
kubectl exec -it $POD -n student-portal -- wget -qO- http://localhost:8080/actuator/health/readiness


# ── PRACTICAL 6: Rolling update ───────────────────────────────────────
#
# Update the app to a new version with ZERO DOWNTIME.
# (We'll build a v2.0.0 image — you can change something in the HTML first)
#
# Step 1: Make a small change (e.g., edit the welcome message in DataSeeder.java)
# Step 2: Build the new image
eval $(minikube docker-env)
docker build -t student-portal:2.0.0 .
#
# Step 3: Update the Deployment to use the new image
kubectl set image deployment/student-portal-deployment \
  student-portal=student-portal:2.0.0 -n student-portal
#
# Step 4: Watch the rolling update happen
kubectl rollout status deployment/student-portal-deployment -n student-portal
kubectl get pods -n student-portal -w
# You'll see: old pods terminate one by one, new pods start one by one
# The service always has at least 2 pods serving traffic (maxUnavailable: 0)
#
# Step 5: See the update history
kubectl rollout history deployment/student-portal-deployment -n student-portal


# ── PRACTICAL 7: Rollback ─────────────────────────────────────────────
#
# Something went wrong with v2.0.0! Roll back to v1.0.0 instantly.
kubectl rollout undo deployment/student-portal-deployment -n student-portal
#
# Watch pods roll back
kubectl rollout status deployment/student-portal-deployment -n student-portal
kubectl get pods -n student-portal -w
#
# Rollback to a specific revision:
kubectl rollout history deployment/student-portal-deployment -n student-portal
kubectl rollout undo deployment/student-portal-deployment \
  --to-revision=1 -n student-portal


# ── PRACTICAL 8: Debugging toolkit ───────────────────────────────────
#
POD=$(kubectl get pods -n student-portal -o jsonpath='{.items[0].metadata.name}')

# View live logs (Spring Boot startup + request logs)
kubectl logs $POD -n student-portal

# Stream logs live (like tail -f)
kubectl logs $POD -n student-portal -f

# View previous container's logs (after a crash)
kubectl logs $POD -n student-portal --previous

# Everything about the pod (the first place to look when something breaks!)
kubectl describe pod $POD -n student-portal
# → Scroll to the "Events:" section — it shows EXACTLY what K8s did and why

# Get a shell inside the container
kubectl exec -it $POD -n student-portal -- /bin/sh
# Inside the container you can:
#   ls /data                              ← see the H2 database file
#   cat /etc/hostname                     ← the pod name
#   wget -qO- localhost:8080              ← test the app from inside
#   env | grep APP                        ← see ConfigMap + Secret env vars
#   env | grep POD                        ← see Downward API values
#   exit

# Resource usage (requires metrics-server)
kubectl top pods -n student-portal
kubectl top nodes

# All events in the namespace (sorted by time)
kubectl get events -n student-portal --sort-by='.metadata.creationTimestamp'


# ┌─────────────────────────────────────────────────────────────────────┐
# │  SECTION 11 — H2 DATABASE CONSOLE                                   │
# └─────────────────────────────────────────────────────────────────────┘
#
# H2 has a built-in web console for browsing the live database.
# Access it at: http://<minikube-url>/h2-console
#
# Connection settings:
#   Driver Class: org.h2.Driver
#   JDBC URL:     jdbc:h2:file:/data/studentdb
#   Username:     sa
#   Password:     (leave empty)
#
# From the console you can:
#   SELECT * FROM STUDENTS;
#   INSERT INTO STUDENTS ...;
#   DELETE FROM STUDENTS WHERE ID = 1;
#
# Try it, then refresh the app — changes are reflected live!


# ┌─────────────────────────────────────────────────────────────────────┐
# │  SECTION 12 — UNDERSTANDING THE CONFIG INJECTION                    │
# └─────────────────────────────────────────────────────────────────────┘
#
# HOW SPRING BOOT READS KUBERNETES ENVIRONMENT VARIABLES:
#
#   ConfigMap key:     APP_NAME
#   Becomes env var:   APP_NAME=Student Portal — K8s Demo
#   Spring converts:   APP_NAME → app.name  (underscore → dot, lowercase)
#   Java reads:        @Value("${app.name}") private String appName;
#
#   ConfigMap key:     SPRING_DATASOURCE_URL
#   Spring converts:   SPRING_DATASOURCE_URL → spring.datasource.url
#   This OVERRIDES the value in application.properties automatically!
#
# This convention (SCREAMING_SNAKE_CASE env var → dot.notation property)
# is called "Relaxed Binding" in Spring Boot. Very powerful for K8s!
#
# You can verify this inside the pod:
#   kubectl exec -it <pod> -n student-portal -- env | grep APP
#   → APP_NAME=Student Portal — K8s Demo
#   → APP_ENVIRONMENT=minikube
#   → APP_WELCOME_MESSAGE=Running on Kubernetes!...
#   → APP_ADMIN_USERNAME=k8s-admin    ← from Secret!
#   → APP_ADMIN_PASSWORD=SuperSecret@K8s2024  ← from Secret!


# ┌─────────────────────────────────────────────────────────────────────┐
# │  SECTION 13 — CLEANUP                                               │
# └─────────────────────────────────────────────────────────────────────┘

# Delete everything in the namespace (Service, Deployment, Pods, etc.)
kubectl delete -f k8s/ -n student-portal
# Or delete by label:
kubectl delete all -l app=student-portal -n student-portal

# Delete the namespace itself (removes everything inside it)
kubectl delete namespace student-portal

# Reset default namespace to "default"
kubectl config set-context --current --namespace=default

# Stop minikube (saves RAM — cluster state preserved)
minikube stop

# Delete the cluster entirely (fresh start next time)
minikube delete


# ┌─────────────────────────────────────────────────────────────────────┐
# │  QUICK REFERENCE — Commands to memorise                             │
# └─────────────────────────────────────────────────────────────────────┘

# Context
kubectl config get-contexts                        # list all clusters
kubectl config use-context minikube                # switch cluster
kubectl config set-context --current --namespace=student-portal  # set default ns

# Namespace
kubectl get namespaces                             # list all namespaces
kubectl create namespace my-ns                     # quick create

# Apply / Delete
kubectl apply -f k8s/                             # apply all files in folder
kubectl delete -f k8s/                            # delete all from files
kubectl apply -f 03-deployment.yml                # apply single file

# Get resources
kubectl get all -n student-portal                 # everything in namespace
kubectl get pods -n student-portal -o wide        # pods with node/IP info
kubectl get pods -n student-portal -w             # watch live

# Inspect
kubectl describe pod <name> -n student-portal     # full pod details + events
kubectl logs <pod> -n student-portal -f           # stream logs
kubectl exec -it <pod> -n student-portal -- sh    # get shell inside

# Scale + Rollout
kubectl scale deployment <name> --replicas=4 -n student-portal
kubectl rollout status deployment/<name> -n student-portal
kubectl rollout undo deployment/<name> -n student-portal
kubectl rollout history deployment/<name> -n student-portal

# minikube
eval $(minikube docker-env)                        # use minikube's docker
minikube service <svc> -n student-portal --url    # get service URL
minikube start / stop / delete                    # cluster lifecycle


# ┌─────────────────────────────────────────────────────────────────────┐
# │  COMMON ERRORS AND FIXES                                            │
# └─────────────────────────────────────────────────────────────────────┘

# Error: ImagePullBackOff
#   Cause: K8s tried to pull image from Docker Hub and failed
#   Fix:   Make sure imagePullPolicy: Never is in the Deployment
#          AND you ran `eval $(minikube docker-env)` before docker build

# Error: CrashLoopBackOff
#   Cause: Container starts but immediately crashes
#   Fix:   kubectl logs <pod> -n student-portal --previous
#          Look for Java stack trace or startup error

# Error: Pending (pod stuck)
#   Cause: Insufficient resources on the node, or PVC can't bind
#   Fix:   kubectl describe pod <pod> -n student-portal
#          Check the Events: section at the bottom

# Error: 0/1 containers ready (readiness probe failing)
#   Cause: App not fully started yet, or probe path is wrong
#   Fix:   Wait 45 seconds (initialDelaySeconds)
#          kubectl describe pod <pod> → check probe settings
#          kubectl logs <pod> → check for startup errors

# Error: "no kind 'pod' is registered"
#   Cause: kind: pod (lowercase p)
#   Fix:   kind: Pod (capital P — Kubernetes is case-sensitive!)

# Error: cannot apply to namespace X (namespace mismatch)
#   Cause: namespace: in YAML doesn't match where you're applying
#   Fix:   Always set namespace: student-portal in metadata
#          AND use -n student-portal in kubectl commands
