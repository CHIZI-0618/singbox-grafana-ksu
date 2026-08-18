.PHONY: build validate verify clean

ROOT := $(abspath $(dir $(lastword $(MAKEFILE_LIST))))

build:
	./scripts/build.sh

validate: build
	./scripts/validate.sh
	./scripts/test-config-generation.sh

verify:
	./scripts/verify-upstream.sh

clean:
	rm -rf -- "$(ROOT)/build"
