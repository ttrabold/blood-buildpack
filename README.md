# Blood buildpack

A Cloud Foundry buildpack for [Blood](https://blood-lang.org/) apps. It installs Blood and Clang,
compiles your app during staging and starts the result.

> Blood is early pre-alpha, and its authors say its TLS and cryptography must not be used in
> production. Cloud Foundry's router normally handles HTTPS, so the app itself only needs plain HTTP.

## Use it

Your app needs a `package.blood` (or `workspace.blood`) in its root folder, and it must listen on
all addresses, on the port in `$PORT`. [`fixtures/hello-web`](fixtures/hello-web) is a complete
example. Note that `http.serve` listens on 127.0.0.1 only: use `http.ANY_ADDR`, as the example does.

As a platform admin, build the zip and install it:

```sh
./scripts/package.sh --cached
cf create-buildpack blood blood-buildpack-cached-v0.2.0.zip 99 --enable
cd fixtures/hello-web && cf push
```

Without admin rights, push with the repository's URL. Cloud Foundry must be able to read it, so this
needs a public repository or credentials in the URL:

```sh
cf push my-app -b https://github.com/ttrabold/blood-buildpack.git -s cflinuxfs5
```

## Online or cached

| | `package.sh` or Git URL | `package.sh --cached` |
|---|---|---|
| Size | A few KB | About 230 MB |
| Staging downloads | Blood (144 MB) and LLVM (1 GB) from github.com on the first push; cached after that | Nothing, for the default Blood version |
| First staging | Under 3 minutes in our test, then 17 seconds from the cache. Slow cells take longer, and Cloud Foundry's default limit is 15 minutes | 12 seconds in our test |

Blood packages such as `http` come from github.com in both cases. To stage with no internet access,
use the cached zip and put the packages in the app folder before you push:

```sh
BLOOD_PKG_CACHE=/tmp/blood-pkgs blood pkg fetch   # Blood wants this outside the project
cp -r /tmp/blood-pkgs .blood-pkgs
```

The buildpack uses `.blood-pkgs` when it exists, and leaves it out of the droplet.

## Settings

Set these under `env:` in `manifest.yml`, or with `cf set-env` followed by `cf restage`.

| Variable | Meaning | Default |
|---|---|---|
| `BLOOD_VERSION` | Blood version | `toolchain` in `workspace.blood` or `package.blood`, else 0.0.26 |
| `BLOOD_ENTRY` | Program to build, such as `app.main` | `entry` in `package.blood` |
| `BLOOD_BUILD_FLAGS` | Extra flags for `blood build`, such as `--opt 3` | none |
| `BLOOD_CPU` | CPU to compile for | `x86-64-v3` (needs AVX2) |

A `command` in `manifest.yml` or a `Procfile` replaces the start command, which is
`./.blood-buildpack/app`. Commit `package.lock`; without it, staging resolves the packages and warns.

## How it works

| Script | What it does |
|---|---|
| `bin/detect` | Accepts an app with `package.blood` or `workspace.blood` in its root folder |
| `bin/supply` | Checks and unpacks Blood and Clang into the dependency folder |
| `bin/finalize` | Fetches packages, compiles the app, and removes the compilers from the droplet |
| `bin/release` | Prints the start command |

The target stack is cflinuxfs5 on x86_64; cflinuxfs4 works too. Both have GCC but no Clang, and Blood
needs Clang 16 or newer, so the buildpack adds LLVM's own 17.0.6 build. Versions and checksums are in
`lib/versions.sh`.

## Test it

```sh
./scripts/test.sh
```

This stages the example in the real `cloudfoundry/cflinuxfs5` image with Cloud Foundry's own builder
and launcher, starts it and sends it requests. It needs Docker, Go, git and unzip.
To test on cflinuxfs4, set `STACK_IMAGE=cloudfoundry/cflinuxfs4`.

It has not been tested on a real Cloud Foundry installation yet.

## License

Apache License 2.0, like the official Cloud Foundry buildpacks. See [LICENSE](LICENSE) and
[NOTICE](NOTICE).
