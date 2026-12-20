# QuakeWatch Helm chart

The production values implement the workload in `k8s/kustomization.yaml`: ConfigMap,
Deployment, NodePort Service, CPU HPA, and health-check CronJob. The legacy
standalone Pod is excluded. Helm uses the release namespace; `--create-namespace`
replaces the standalone Namespace manifest.

Run from the repository root with Helm and a configured Kubernetes cluster.
Autoscaling requires Metrics Server (or another `metrics.k8s.io` provider).

```bash
helm lint helm/quakewatch -f helm/quakewatch/values-prod.yaml
helm template quakewatch helm/quakewatch --namespace quakewatch \
  -f helm/quakewatch/values-prod.yaml
helm upgrade --install quakewatch helm/quakewatch \
  --namespace quakewatch --create-namespace --wait \
  -f helm/quakewatch/values-prod.yaml
kubectl -n quakewatch rollout status deployment/quakewatch
helm test quakewatch --namespace quakewatch
```

`values.yaml` contains shared QuakeWatch defaults: image, Flask configuration,
resources, probes, and scheduled health checks. On its own it runs QuakeWatch
with one replica and a ClusterIP Service. Environment files contain only
exposure and scaling settings; select one with `-f`:

| File | Behavior |
|---|---|
| `values-prod.yaml` | Matches `k8s/`: NodePort 30080, CPU HPA with 3–10 replicas. |
| `values-dev.yaml` | One replica, ClusterIP Service, autoscaling disabled. |

All configurations share image `alextsi037/quakewatch_app:v1.0.1`, Flask port 5000,
Service port 80, resource requests/limits, `/health` probes,
and a health check every minute. Production targets 70% CPU. The Deployment omits
`replicas` while autoscaling is enabled. ConfigMap changes trigger a rollout on
Helm upgrade. Names and selectors follow the Helm release, isolating its Pods.

Open `http://<node-ip>:30080`, or forward the Service:

```bash
kubectl -n quakewatch port-forward service/quakewatch 8080:80
curl -fsS http://localhost:8080/health
```

Customize with a values file (`-f my-values.yaml`) or `--set`. For example:

```bash
helm upgrade --install demo helm/quakewatch \
  --namespace demo --create-namespace \
  -f helm/quakewatch/values-dev.yaml
```

`config.env.FLASK_RUN_PORT` sets both the Flask environment variable and the
container's named HTTP port. Use `--set-string` when overriding environment
variables. The shared `image.tag` defaults to the chart's QuakeWatch `appVersion`
(`v1.0.1`). The existing scaffold's
Ingress, HTTPRoute, and dedicated ServiceAccount are disabled in both environment files.
Do not put secrets in `config.env`.

## Existing Kustomize deployments

Helm does not automatically adopt resources created by `kubectl apply -k k8s/`.
Do not install the default release over those resources without planning a
migration. To evaluate Helm alongside them, use a different release and namespace
and the development values as above: NodePort 30080 is cluster-wide and
cannot be shared by two Services. Continue managing each deployment with its
original tool until the migration is complete.

## Checks and removal

The rendering check requires Python with PyYAML and the Helm binary:

```bash
python3 helm/quakewatch/checks/render.py
helm uninstall quakewatch --namespace quakewatch
```

The check verifies shared QuakeWatch defaults, compares production values with the source
manifests, checks development settings, and verifies custom
names, ports, replica settings, and resource references. `helm test` checks the
running Service's `/health` endpoint, which does not verify USGS availability.
Uninstall removes the release's resources; the namespace remains.

As with the source manifests, this educational setup uses Flask's development
server and ephemeral container logs.
