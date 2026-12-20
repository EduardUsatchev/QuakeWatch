# QuakeWatch Kubernetes manifests

This directory runs QuakeWatch with a Service, configuration, CPU autoscaling,
and a scheduled health check. Run the commands below from the repository root.

## Files

| File | Purpose |
|---|---|
| [namespace.yaml](namespace.yaml) | Creates the `quakewatch` namespace used by all application resources. |
| [configmap.yaml](configmap.yaml) | Supplies non-secret Flask CLI settings: the app factory, bind address, port 5000, and debug disabled. |
| [deployment.yaml](deployment.yaml) | Runs `alextsi037/quakewatch_app:v1.0.1`, loads the ConfigMap, and defines resource requests, limits, and health probes. |
| [service.yaml](service.yaml) | Selects application Pods by label and forwards port 80 to their named `http` port (5000). Exposes NodePort 30080. |
| [hpa.yaml](hpa.yaml) | Scales the Deployment between 3 and 10 replicas using average CPU utilization. |
| [cronjob.yaml](cronjob.yaml) | Calls the Service's `/health` endpoint every minute with a 10-second timeout. Overlapping runs are skipped; failed Jobs are not retried. Keeps the last three successful and three failed Jobs. |
| [kustomization.yaml](kustomization.yaml) | Lists the resources applied together with `kubectl apply -k k8s/`. |
| [pod.yaml](pod.yaml) | Legacy standalone example, excluded from Kustomize. It is not managed by the Deployment or HPA and lacks the ConfigMap settings and named Service target port. Its declared port 80 does not change Flask's listening port. |

## How they work together

The Deployment loads ConfigMap values as environment variables and starts Flask
using `python -m flask run`. This overrides the image's normal `python app.py`
startup so the CLI settings take effect. `FLASK_APP` selects the `create_app`
factory; `FLASK_RUN_HOST=0.0.0.0` allows traffic from outside the container.

The Service finds replicas through the `app.kubernetes.io/name: quakewatch-app`
label. Requests follow this path:

```text
Client -> node IP:30080 -> Service:80 -> ready Pod's http port:5000
CronJob ----------------> Service:80 -> ready Pod's /health endpoint
```

The readiness probe controls whether a Pod receives Service traffic. The liveness
probe restarts a container after repeated health-check failures. The CronJob tests
the Service path separately; one successful request does not verify every replica.
The `/health` endpoint checks app responsiveness, not USGS API availability.

The HPA targets 70% of the requested CPU, averaged across replicas. Each container
requests `100m` (0.1 CPU core), so the target is `70m` per Pod. The `500m` CPU
limit is not the utilization baseline. The Deployment omits `replicas` so applying
it again does not overwrite the HPA's replica count.

## Deploy and verify

You need a Kubernetes cluster, `kubectl` configured for that cluster, access to
the container images, and a working `metrics.k8s.io` API (usually Metrics Server).

```bash
kubectl top nodes
kubectl apply -k k8s/
kubectl -n quakewatch rollout status deployment/quakewatch
kubectl -n quakewatch get pods,svc,hpa,cronjobs
```

Use `-k k8s/` rather than `-f k8s/` to exclude the standalone Pod example.
If you previously created that example, remove it by its exact name:

```bash
kubectl -n quakewatch delete pod quakewatch
```

Open `http://<node-ip>:30080` if your network and firewall allow access to the
node. For local access without opening a NodePort connection:

```bash
kubectl -n quakewatch port-forward service/quakewatch 8080:80
```

In another terminal:

```bash
curl -fsS http://localhost:8080/health
```

Inspect autoscaling and scheduled checks:

```bash
kubectl -n quakewatch top pods
kubectl -n quakewatch describe hpa quakewatch
kubectl -n quakewatch get jobs
```

Metrics may take a few minutes to appear. If the HPA continues to show an unknown
CPU value, check its events with `describe hpa` and confirm `kubectl top pods`
works. Low CPU usage should keep the Deployment at its minimum of three replicas.

## Update configuration

Edit `configmap.yaml`, then apply it and restart the Deployment: existing Pods
do not reload ConfigMap-backed environment variables automatically.

```bash
kubectl apply -k k8s/
kubectl -n quakewatch rollout restart deployment/quakewatch
kubectl -n quakewatch rollout status deployment/quakewatch
```

Keep `FLASK_RUN_PORT` and the Deployment's `http` container port aligned. The
Service and probes use that port name. Store credentials in Secrets, not this
ConfigMap.

This educational setup uses Flask's development server. Application log files
under `/app/logs` are ephemeral because no persistent volume is configured.
