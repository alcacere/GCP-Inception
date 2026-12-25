.PHONY: bootstrap lint plan apply destroy

ENV ?= dev

bootstrap:
	terraform -chdir=infra/bootstrap init
	terraform -chdir=infra/bootstrap apply

lint:
	terraform fmt -check -recursive
	terraform -chdir=infra/bootstrap validate
	tflint --chdir=infra/bootstrap
	terraform -chdir=infra/envs/$(ENV) validate
	tflint --chdir=infra/envs/$(ENV) --recursive

plan:
	terraform -chdir=infra/envs/$(ENV) init
	terraform -chdir=infra/envs/$(ENV) plan

apply:
	terraform -chdir=infra/envs/$(ENV) init
	terraform -chdir=infra/envs/$(ENV) apply

destroy:
	terraform -chdir=infra/envs/$(ENV) destroy

secrets:
	./srcs/requirements/tools/seed-secrets.sh