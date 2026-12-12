	SLOTH_VERSION ?= v0.14.0
	SLOTH_IMG     ?= ghcr.io/slok/sloth:$(SLOTH_VERSION)
	PROM_IMG      ?= prom/prometheus:v2.53.0
	CM_OUT        ?= sloth/ConfigMap/sloth-prometheus-rules.yaml
	.PHONY: render check build apply
	# 1. 渲染：SLO 源文件 → Prometheus 规则 → 包装成 ConfigMap 清单
	render:
		@rm -rf .render && mkdir -p .render
		@for f in sloth/slos/*.yaml; do \
			echo ">>> rendering $$f"; \
			docker run --rm -v $(CURDIR):/w -w /w \
				$(SLOTH_IMG) generate -i $$f -o .render/$$(basename $$f); \
		done
		@kubectl create configmap sloth-prometheus-rules \
			--namespace monitoring \
			--from-file=.render/ \
			--dry-run=client -o yaml > $(CM_OUT)
		@echo ">>> 已生成 $(CM_OUT)"
	# 2. 校验：promtool 检查每份渲染产物（坏规则会导致 Prometheus 加载失败）
	check: render
		@for f in .render/*.yaml; do \
			docker run --rm -v $(CURDIR):/w -w /w \
				--entrypoint promtool $(PROM_IMG) check rules $$f || exit 1; \
		done
	# 3. 渲染最终 YAML（本地调试 / GitOps diff）
	build: check
		kustomize build .
	# 4. 直连发布（无 ArgoCD/Flux 时）
	apply: check
		kustomize build . | kubectl apply -f -
