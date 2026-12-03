# Website

The landing page served at <https://syshot.2d1ksoft.com>. Plain HTML and CSS,
no build step.

```sh
# Preview locally
python3 -m http.server --directory public 8080

# Or as it runs in production
docker build -t syshot-site . && docker run --rm -p 8080:80 syshot-site
```

Deployment: any Docker host. On Dokploy, create an application from this
repository with build type **Dockerfile**, build path `website`, port `80`,
and attach the domain `syshot.2d1ksoft.com`.
