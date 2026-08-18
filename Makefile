.PHONY: build validate verify clean

build:
	./scripts/build.sh

validate: build
	./scripts/validate.sh
	./scripts/test-config-generation.sh

verify:
	./scripts/verify-upstream.sh

clean:
	rm -rf -- build
