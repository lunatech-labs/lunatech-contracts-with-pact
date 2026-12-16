# Contract testing with Pact: try it yourself

Two small Scala services and a Pact Broker, to run consumer-driven contract testing on your own machine: publish a contract, verify it, and see the deploy gate block a breaking change.

```mermaid
flowchart LR
    S["storefront<br/>consumer · the web shop"]
    B[("Pact Broker")]
    C["product-catalogue<br/>provider · the product API"]
    E["test / production"]

    S == "at runtime: GET /products/{id}" ==> C
    S -- "1 · publish contract" --> B
    B -- "2 · fetch contract" --> C
    C -- "3 · publish result" --> B
    B -- "4 · can-i-deploy? only a yes deploys" --> E
```

## Quickstart

You need **Docker** with **Compose v2**, **Java 17+** and **sbt**.

```bash
make demo     # checks prerequisites, starts the Pact Broker, then guides you: about 40 Enter presses, 15 minutes
make down     # afterwards: stop the broker
```

Keep http://localhost:9292 open next to your terminal: every step shows up there. Running it again starts over. Port taken? `export BROKER_PORT=9393` first.

| Command | What it does |
|---|---|
| `make demo` | The guided demo. `FROM=2b` starts at an act (earlier acts run silently); `VERBOSE=1` shows all output. |
| `make demo-auto` | The whole demo without pauses (about 3 minutes); fails on any unexpected outcome. |
| `make down` | Stop the broker. |

## Walkthrough

[docs/walkthrough.md](docs/walkthrough.md) explains every step of the demo, with the commands it runs, their output and broker screenshots. [scenarios/](scenarios/README.md) has the code change behind each step.

## What is in this repository

```
.
├── Makefile                 the commands above, plus the steps the demo runs
├── docker-compose.yml       Pact Broker + Postgres on http://localhost:9292
├── storefront/              CONSUMER: a client for the catalogue
│   └── src/test/.../CatalogueClientPactSuite.scala        the consumer pact test
├── product-catalogue/       PROVIDER: the product API
│   └── src/test/.../CataloguePactVerificationSuite.scala  the provider verification
├── docs/                    walkthrough, screenshots
├── scenarios/               one patch per demo step
└── scripts/                 demo, deploy gate, step switcher, prerequisite check
```

The services share one sbt build only to keep the demo fast. In real life they are two repositories, and the broker is the only thing they share.

Pact documentation: https://docs.pact.io
