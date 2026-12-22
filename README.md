# DevOps Project: Docker, Kubernetes and Terraform

A hands-on project where I create a small Python API, put it inside a docker container, run it on a local Kubernetes cluster, and then describe the whole setup as code with Terraform. Everything runs locally and is 100% free.

![Python](https://img.shields.io/badge/Python-3.12-3776AB?logo=python&logoColor=white)
![Docker](https://img.shields.io/badge/Docker-2496ED?logo=docker&logoColor=white)
![Kubernetes](https://img.shields.io/badge/Kubernetes-326CE5?logo=kubernetes&logoColor=white)
![Terraform](https://img.shields.io/badge/Terraform-7B42BC?logo=terraform&logoColor=white)
![Ubuntu](https://img.shields.io/badge/Ubuntu-E95420?logo=ubuntu&logoColor=white)

![Project overview](docs/images/flujo-general.png)

## Table of contents

- [Objective](#objective)
- [Repository structure](#repository-structure)
- [Requirements](#requirements)
- [Phase 1: Docker](#phase-1-docker)
- [Phase 2: Kubernetes](#phase-2-kubernetes)
- [Phase 3: Terraform](#phase-3-terraform)
- [Final cleanup](#final-cleanup)
- [How the three phases connect](#how-the-three-phases-connect)
- [Problems I ran into](#problems-i-ran-into)

## Objective

I wanted to learn the basics of DevOps by building one project from start to finish, where each tool builds on the previous one. I already knew Python and some Bash, but this was my first real contact with Docker, Kubernetes and Terraform.

| Phase | Tool | What I did |
|---|---|---|
| 1 | **Docker** | Packaged a Flask API into an image |
| 2 | **Kubernetes** (kind) | Ran that image on a local cluster with 2 replicas, load balancing and rolling updates |
| 3 | **Terraform** | Recreated the same setup with declarative code and variables |

## Repository structure

```
.
├── app/
├── k8s/
├── terraform/
└── docs/images/
```

## Requirements

- Ubuntu (or any Linux)
- Docker Desktop
- Kubernetes
- Terraform

```bash
docker --version
kubectl version --client
terraform version
kind --version
```

---

## Phase 1: Docker

**The problem it solves:** Docker puts the app and everything it needs in a box that runs the same way anywhere, not just in the pc that made it.

- **Image**: Is the app + Python + dependencies.
- **Container**: An image that is running. Can run as many as needed.
- **Dockerfile**: The instructions to build the image.

### The app: `app/app.py`

```python
import os
import socket
from flask import Flask, jsonify

app = Flask(__name__)


@app.route("/")
def home():
    return jsonify(
        mensaje=os.getenv("MENSAJE", "Hola desde mi app"),
        version=os.getenv("APP_VERSION", "1.0"),
        host=socket.gethostname(),
    )


@app.route("/health")
def health():
    return jsonify(status="ok")


if __name__ == "__main__":
    app.run(host="0.0.0.0", port=5000)
```

And its dependencies, in `app/requirements.txt` (Plain text):

```
flask==3.0.3
```

### The Dockerfile: `app/Dockerfile`

```dockerfile
FROM python:3.12-slim

WORKDIR /app

COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

COPY app.py .

EXPOSE 5000

CMD ["python", "app.py"]
```

### Build and run

```bash
cd app

docker build -t mi-app:1.0 .

docker images

docker run -d -p 5000:5000 --name mi-app mi-app:1.0

curl localhost:5000
curl localhost:5000/health
```

![Building the image](docs/images/1.png)

![App response in Docker](docs/images/2.png)

Some commands to explore, and how to pass an environment variable:

```bash
docker ps
docker logs mi-app
docker exec -it mi-app bash
docker rm -f mi-app

docker run -d -p 5000:5000 -e MENSAJE="Hola Docker" --name mi-app mi-app:1.0
curl localhost:5000
```

![Environment variable in action](docs/images/3.png)

When I finished, I cleaned up with `docker rm -f mi-app`.

### What I learned

1. Docker images retain cache and when something changes, rebuilds everything after that line of code, so I put the things that most change at the end, in this case the `app.py`so everything before just gets drawn from cache instead of downloading again. 
2. Environment variables (`-e MENSAJE=...`) let me change the behavior without touching the code.

---

## Phase 2: Kubernetes

**The problem it solves:** Kubernetes can create multiple copies of the same container, keep them always running and substitute one if it crashes. Even update them without downtime.

| Piece | What it does |
|---|---|
| **Pod** | Runs my container |
| **Deployment** | Keeps a number of pods alive |
| **Service** | Stable address that spreads traffic across pods |

![Architecture on Kubernetes](docs/images/arquitectura-k8s.png)

### Create the cluster with kind

I used kind (Kubernetes in Docker). Each node of the cluster runs as a Docker container, so I get a full cluster on my laptop without needing virtual machines.

```bash
kind create cluster --name aprendiendo
kubectl cluster-info --context kind-aprendiendo
kubectl get nodes
```

![Cluster node ready](docs/images/4.png)

kind runs in isolated containers and **can't see the images from my local Docker**, so I have to load them:

```bash
kind load docker-image mi-app:1.0 --name aprendiendo
```

### The Deployment: `k8s/deployment.yaml`

```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: mi-app
spec:
  replicas: 2
  selector:
    matchLabels:
      app: mi-app
  template:
    metadata:
      labels:
        app: mi-app
    spec:
      containers:
        - name: mi-app
          image: mi-app:1.0
          ports:
            - containerPort: 5000
          env:
            - name: MENSAJE
              value: "Hola desde Kubernetes"
          readinessProbe:
            httpGet:
              path: /health
              port: 5000
```

### The Service: `k8s/service.yaml`

```yaml
apiVersion: v1
kind: Service
metadata:
  name: mi-app
spec:
  selector:
    app: mi-app
  ports:
    - port: 80
      targetPort: 5000
```

### Apply and observe

```bash
kubectl apply -f k8s/

kubectl get deployments
kubectl get pods
kubectl get services
kubectl describe pod <pod-name>
kubectl logs <pod-name>
```

![Pods running](docs/images/5.png)

### Access the app

```bash
kubectl port-forward service/mi-app 8080:80
```

This keeps the terminal busy. In **another terminal**:

```bash
curl localhost:8080
```

![Access through port-forward](docs/images/6.png)

### See the load balancing between replicas

`port-forward` connects to a single pod, so to see the traffic being spread I make the requests from inside the cluster:

```bash
kubectl run probando --rm -it --image=curlimages/curl --restart=Never -- \
  sh -c 'for i in $(seq 1 6); do curl -s mi-app; echo; done'
```

The `host` field keeps changing between the two pods, so the Service is balancing the traffic.

![Load balancing between replicas](docs/images/7.png)

### Experiments

**Scale:**

```bash
kubectl scale deployment mi-app --replicas=4
kubectl get pods
```

**Self-healing:** delete a pod and watch Kubernetes create a new one.

```bash
kubectl delete pod <pod-name>
kubectl get pods -w
```

![Self-healing](docs/images/8.png)

**Rolling update (no downtime):** I edited `app/app.py` and changed the default value of `APP_VERSION` to `"2.0"`. Then:

```bash
cd app
docker build -t mi-app:2.0 .
kind load docker-image mi-app:2.0 --name aprendiendo

kubectl set image deployment/mi-app mi-app=mi-app:2.0
kubectl rollout status deployment/mi-app
```

![Rolling update](docs/images/9.png)

**Roll back:**

```bash
kubectl rollout undo deployment/mi-app
```

### Clean up before phase 3

Terraform can create the resources from scratch, so I deleted the ones I had created by hand:

```bash
kubectl delete -f k8s/
```

### What I learned

1. Kubernetes is declarative. I write the state I want `replicas: 2` and it takes care of reaching it and keeping it.
2. Kubernetes is self-healing, deleted a pod on purpose and Kubernetes created another one by itself.
3. Rolling update: I change the image version and Kubernetes replaces the pods little by little, with no downtime. With `rollout undo` I can go back.

---

## Phase 3: Terraform

**The problem it solves:** in phase 2 I applied YAML by hand. Terraform lets me describe the infrastructure as reusable code, with variables and a clear record of what changed. It's also declarative: I describe the final state and it works out what to create, change or delete. The steps are always `init`, `plan`, `apply`.

### The code: `terraform/main.tf`

```hcl
terraform {
  required_providers {
    kubernetes = {
      source  = "hashicorp/kubernetes"
      version = "~> 2.30"
    }
  }
}

provider "kubernetes" {
  config_path    = "~/.kube/config"
  config_context = "kind-aprendiendo"
}

variable "replicas" {
  type    = number
  default = 2
}

variable "mensaje" {
  type    = string
  default = "Hola desde Terraform"
}

resource "kubernetes_deployment" "mi_app" {
  metadata {
    name   = "mi-app"
    labels = { app = "mi-app" }
  }

  spec {
    replicas = var.replicas

    selector {
      match_labels = { app = "mi-app" }
    }

    template {
      metadata {
        labels = { app = "mi-app" }
      }

      spec {
        container {
          name  = "mi-app"
          image = "mi-app:1.0"

          port {
            container_port = 5000
          }

          env {
            name  = "MENSAJE"
            value = var.mensaje
          }

          readiness_probe {
            http_get {
              path = "/health"
              port = 5000
            }
            initial_delay_seconds = 3
          }
        }
      }
    }
  }
}

resource "kubernetes_service" "mi_app" {
  metadata {
    name = "mi-app"
  }

  spec {
    selector = { app = "mi-app" }

    port {
      port        = 80
      target_port = 5000
    }
  }
}

output "deployment_name" {
  value = kubernetes_deployment.mi_app.metadata[0].name
}
```

It is the same information as the YAML files from phase 2, but in HCL syntax and with variables.

### The Terraform workflow

```bash
cd terraform

terraform init
terraform fmt
terraform validate
terraform plan
terraform apply
```

In the `plan` output, `+` means create, `~` means modify and `-` means destroy.

![terraform plan](docs/images/10.png)

![terraform apply](docs/images/11.png)

Check that it worked:

```bash
kubectl get pods
kubectl port-forward service/mi-app 8080:80
curl localhost:8080
```

### Change the infrastructure

```bash
terraform apply -var="replicas=3" -var="mensaje=Cambiado con Terraform"
```

The `plan` shows `~` (modify), not a full recreate. With `kubectl get pods` I confirmed there were now 3 pods.

![Change using variables](docs/images/12.png)

### Inspect the state

```bash
terraform show
terraform state list
```

`terraform.tfstate` is the file where Terraform remembers what it created. It is never edited by hand and it is not committed to Git because it can contain sensitive data. That is why it is in the `.gitignore`.

### Destroy everything

```bash
terraform destroy
kubectl get pods
```

![terraform destroy](docs/images/13.png)

### What I learned

1. Terraform is also declarative. I describe the end result and it works out what to do.
2. Variables let me change values (`-var="replicas=3"`) without editing the code. Only changes what it needs to, not everything.
3. `terraform.tfstate` is Terraform's memory. It is not edited by hand and not pushed to Git.

---

## Final cleanup

```bash
kind delete cluster --name aprendiendo
docker system prune
```

Since everything lives in files, I can rebuild the whole environment from scratch whenever I want.

## How the three phases connect

| Tool | Utility |
| --- | --- |
| **Docker** | Creates the image |
| **Kubernetes** | Runs it and keeps it alive |
| **Terraform** | Describes and automates all of the above as code |

## Problems I ran into

### 1. Docker could not connect from Ubuntu (WSL2)

**Error:** `failed to connect to the docker api` when running `docker build`.

**Cause:** Docker Desktop was installed on Windows, and my Ubuntu runs inside WSL2. Ubuntu had no connection to the Docker engine.

**Fix:** Open Docker Desktop (wait for "Engine running") and enable WSL integration for the Ubuntu distro. Verify with `docker info`.

### 2. `curl localhost:5000` failed even though the app was running

**Error:** `curl: (7) Failed to connect to localhost port 5000`, while the container was `Up` and the logs showed Flask running.

**Cause:** By default WSL2 uses NAT networking, so Windows and Ubuntu have different `localhost` addresses. Docker Desktop publishes ports on the Windows `localhost`, which Ubuntu cannot see.

**Fix:** Create `C:\Users\<user>\.wslconfig` with:

    [wsl2]
    networkingMode=mirrored

Then `wsl --shutdown` in PowerShell and reopen Ubuntu. Mirrored mode makes Windows and Ubuntu share the same network, so `localhost` is the same in both. Verify with `wslinfo --networking-mode`.

### 3. `kind create cluster` failed with "Mount denied: /lib/modules"

**Error:** `Mount denied: /lib/modules is inside the WSL distro "Ubuntu". With Docker VMM, only files on Windows drives can be bind-mounted from WSL.`

**Cause:** Docker Desktop was using Docker VMM, which cannot bind-mount folders that live inside Ubuntu. `kind` needs to mount `/lib/modules`.

**Fix:** In Docker Desktop, switch the virtual machine manager from Docker VMM to WSL 2 and turn on WSL Integration for Ubuntu. Restart WSL (`wsl --shutdown`), check that `docker info` works again, and recreate the cluster.

---

Made by [@fcofu](https://github.com/fcofu) for Cloud\DevOps learning purposes.
