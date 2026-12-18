.PHONY: bootstrap lint

ENV ?= dev

bootstrap:
	terraform -chdir=infra/bootstrap init
	terraform -chdir=infra/bootstrap apply

lint:
	terraform fmt -check -recursive
	terraform -chdir=infra/bootstrap validate
	tflint --chdir=infra/bootstrap
