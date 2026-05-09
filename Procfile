# Per CONTEXT.md D-02 — verbatim. Visit http://localhost:7331 in dev (NOT :8080) per D-04.
templ:    templ generate --watch --proxy="http://localhost:8080" --proxybind="0.0.0.0" --proxyport=7331 --notify-proxy
air:      air -c .air.toml
tailwind: tailwindcss-extra -i ./internal/web/styles/input.css -o ./internal/web/static/app.css --watch
gopls:    gopls -mcp.listen=localhost:8092
