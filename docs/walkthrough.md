[← Back to the README](../README.md)

# Walkthrough

What `make demo` does, step by step: the commands it runs, their output, and what to look at in the broker. Each act builds on the previous one. Code changes are patches the demo applies with `make goto` (see [scenarios](../scenarios/README.md)).

Versions are readable numbers here so the broker tells the story; real pipelines use the git SHA. Running `make demo` again starts over.

Pact is **consumer-driven**: the storefront (consumer) writes the contract, listing only what it uses; the product-catalogue (provider) proves its real code meets it. Each act ends with what runs where, because every deploy is checked against that.

| storefront | | product-catalogue | |
|---|---|---|---|
| 1.0.0 | first release | 2.0.0 | first release |
| 1.1.0 | shows product images (`imageUrl`) | 2.1.0 | adds `description` (safe) |
| 1.2.0 | reads `title` instead of `name` | 2.2.0 | renames `name` → `title` (rejected) |
| | | 2.3.0 | adds `imageUrl` |
| | | 2.4.0 | sends `title` and `name` (expand) |
| | | 2.5.0 | sends only `title` (contract) |

## Act 0 · A clean start

```bash
make reset
```

An empty broker with two environments, `test` and `production`, and the original code.

## Act 1 · The happy path: contract, verify, deploy

*The storefront writes a contract, the catalogue proves it meets it, both deploy through the gate: provider first.*

**1. The consumer writes the contract.** The storefront's pact test (`storefront/src/test/scala/storefront/CatalogueClientPactSuite.scala`) declares what it needs:

```scala
.`given`("product p-1001 exists")
.uponReceiving("a request for product p-1001")
.method("GET")
.path("/products/p-1001")
.willRespondWith()
.status(200)
.body(
  PactDslJsonBody()
    .stringType("id", "p-1001")         // any string
    .stringType("name", "Moon Lamp")    // any string
    .intType("priceInCents", 1999)      // any integer
    .stringType("currency", "EUR")
    .booleanType("inStock", true)
)
```

Pact starts a mock catalogue that answers exactly that, and the test calls it with the **real** `CatalogueClient`. If it passes, the contract is written and published:

```bash
make consumer-publish VERSION=1.0.0
```

```
✅ Created storefront version 1.0.0 with branch main
Pact successfully published for storefront version 1.0.0 and provider product-catalogue.
```

**In the broker:** one row, storefront → product-catalogue, not verified yet. The document icon shows the pact as readable API documentation.

![The pact is published but not verified yet](img/01-published-unverified.png)

**2. The provider verifies.** The catalogue's verification test fetches the pact, replays each request against the real catalogue, and compares:

```bash
make provider-verify VERSION=2.0.0
```

```
  Given product p-1001 exists
  a request for product p-1001
      has status code 200 (OK)
      has a matching body (OK)
  Given product p-9999 does not exist
  a request for product p-9999
      has status code 404 (OK)
```

The output marks the pact `[PENDING]`: no catalogue has passed it before (Act 3a shows why that matters). The result goes to the broker: it now knows storefront 1.0.0 × catalogue 2.0.0 work together. It does not know yet that either runs anywhere; only deploys record that.

**3. Deploy, through the gate.** `make deploy` does what a pipeline does: `can-i-deploy`, and only if the answer is yes, `record-deployment`. The storefront tries to go to `test` first:

```bash
make deploy APP=storefront VERSION=1.0.0 ENV=test
```

```
There is no verified pact between version 1.0.0 of storefront and a version of product-catalogue
currently in test (no version is currently recorded as deployed/released in this environment)

❌ Computer says no ¯\_(ツ)_/¯
```

(make adds `Error 1`: the "no" stops the command, as it would stop a pipeline.)

The gate checks against **what really runs in the target environment**, and no catalogue is recorded in `test` yet: the storefront would call nothing. So the provider goes first. Its own gate checks the consumers running in `test`; there are none, so nothing can break and the answer is yes. Then the consumer:

```bash
make deploy APP=product-catalogue VERSION=2.0.0 ENV=test
make deploy APP=storefront        VERSION=1.0.0 ENV=test
make deploy APP=product-catalogue VERSION=2.0.0 ENV=production
make deploy APP=storefront        VERSION=1.0.0 ENV=production
```

**In the broker:** the matrix (grid icon) shows 1.0.0 × 2.0.0 verified, both in test and production.

![The matrix after Act 1: verified, and both versions in test and production](img/02-act1-matrix-deployed.png)

**Now running** in test and production: storefront 1.0.0, catalogue 2.0.0.

## Act 2a · The provider adds a field: safe

*The catalogue adds a field no contract uses → verification passes → it deploys, without asking the storefront team.*

The catalogue adds a `description` (`make goto STEP=2a`):

```diff
-    inStock: Boolean
+    inStock: Boolean,
+    description: String
```

```bash
make provider-verify VERSION=2.1.0                              # passes
make deploy APP=product-catalogue VERSION=2.1.0 ENV=test        # yes
make deploy APP=product-catalogue VERSION=2.1.0 ENV=production  # yes
```

Pact ignores extra fields in a response, and so must the consumer: the storefront's JSON decoder skips keys it doesn't know, as most do by default. This time the gate has a real check: catalogue 2.1.0 against the storefront running in each environment.

**Now running** in test and production: storefront 1.0.0, catalogue 2.1.0.

## Act 2b · The provider renames a field: blocked

*The catalogue renames a field the storefront uses → verification fails → the gate blocks the deploy.*

A tidy-up: `name` becomes `title` (`make goto STEP=2b`). It compiles, and in a real project the catalogue's own unit tests would likely pass too.

```diff
-    name: String,
+    title: String,
```

```bash
make provider-verify VERSION=2.2.0
```

```
      has a matching body (FAILED)

    1.1) body: $ Actual map is missing the following keys: name
```

The failure names the exact field, and it fails the catalogue's build: this contract passed before, so breaking it counts. The failed result is also published to the broker. In a pipeline the red build stops here (ideally on the pull request, before merge); we deploy anyway to show the gate holds too:

```bash
make deploy APP=product-catalogue VERSION=2.2.0 ENV=production
```

```
The verification for the pact between the version of storefront currently in production (1.0.0)
and version 2.2.0 of product-catalogue failed

❌ Computer says no ¯\_(ツ)_/¯
```

**In the broker:** 2.2.0 is red and never gets an environment badge. Production still runs 2.1.0.

![The matrix after Act 2b: 2.2.0 is red and has no environment badge](img/03-act2b-matrix-blocked.png)

There is no test to "fix" on the catalogue side: the contract belongs to the storefront. Undo it: `make goto STEP=2a`. Act 4 does the same rename in an order the gate accepts.

**Now running:** unchanged.

## Act 3a · The consumer needs something new, and ships first: blocked

*The storefront asks for a new field → the catalogue doesn't have it → the storefront is blocked, the catalogue isn't.*

The storefront now expects an `imageUrl` (`make goto STEP=3a`). The client and the pact test change together; the test passes, because it runs against Pact's mock:

```diff
           .booleanType("inStock", true)
+          .stringType("imageUrl", "/images/moon-lamp.png")
```

Publish it. Only the provider's build can check a contract, and the catalogue's code didn't change, so nothing would run it. In a real setup the broker fires a **webhook** when a contract changes, starting the catalogue's verification for the versions that matter: its main branch and what is deployed. Here we run it by hand, as the deployed version, 2.1.0:

```bash
make consumer-publish VERSION=1.1.0
make provider-verify VERSION=2.1.0
```

```
Verifying a pact between storefront (1.1.0) and product-catalogue [PENDING]
```

The old contract (storefront 1.0.0, deployed) still passes. The new one fails, but it is **pending**: no catalogue on main has ever passed it, so the failure doesn't fail the catalogue's build (sbt shows `Skipped 1`). A consumer's new wish shouldn't turn the provider red. Two outcomes, then:

- Catalogue build: ✅ green.
- Result in the broker: ❌ storefront 1.1.0 × catalogue 2.1.0 failed. So:

```bash
make deploy APP=storefront VERSION=1.1.0 ENV=test
```

```
The verification for the pact between version 1.1.0 of storefront and the version of
product-catalogue currently in test (2.1.0) failed

❌ Computer says no ¯\_(ツ)_/¯
```

**Now running:** unchanged. Storefront 1.1.0 waits.

## Act 3b · The provider delivers, then the consumer ships

*The catalogue adds the field → deploys → the waiting storefront version now passes the gate.*

The catalogue team sees the new expectation in the broker and adds `imageUrl` (`make goto STEP=3b`):

```bash
make provider-verify VERSION=2.3.0                                # both pacts pass
make deploy APP=product-catalogue VERSION=2.3.0 ENV=test          # yes
make deploy APP=storefront        VERSION=1.1.0 ENV=test          # yes, now
make deploy APP=product-catalogue VERSION=2.3.0 ENV=production    # yes
make deploy APP=storefront        VERSION=1.1.0 ENV=production    # yes
```

The catalogue's deploys are checked against storefront 1.0.0, which ignores the new field. The storefront rebuilds nothing: same version, same contract, it just asks the gate again.

**Now running** in test and production: storefront 1.1.0, catalogue 2.3.0.

## Act 4 · The rename done properly: expand, migrate, contract

*The catalogue sends old and new (expand) → the storefront switches to new (migrate) → the catalogue drops old (contract).*

The same rename as Act 2b, in three small releases.

```mermaid
flowchart LR
    A["4a · EXPAND<br/>provider 2.4.0<br/>sends name AND title"] --> B["4b · MIGRATE<br/>storefront 1.2.0<br/>reads title"] --> C["4c · CONTRACT<br/>provider 2.5.0<br/>sends only title"]
```

**4a · Expand: the provider sends both** (`make goto STEP=4a`)

```diff
-    name: String,
+    title: String,
 ...
+      // DEPRECATED: still sent while any deployed consumer reads "name". Remove in the contract phase.
+      .add("name", product.title.asJson)
```

```bash
make provider-verify VERSION=2.4.0
make deploy APP=product-catalogue VERSION=2.4.0 ENV=test
make deploy APP=product-catalogue VERSION=2.4.0 ENV=production
```

Storefront 1.1.0 still gets `name`; `title` is an extra field it ignores.

**4b · Migrate: the consumer switches to `title`** (`make goto STEP=4b`)

```diff
-          .stringType("name", "Moon Lamp")
+          .stringType("title", "Moon Lamp")
```

```bash
make consumer-publish VERSION=1.2.0
make provider-verify VERSION=2.4.0       # the webhook, by hand
make deploy APP=storefront VERSION=1.2.0 ENV=test
```

The new contract passes straight away: catalogue 2.4.0 already sends `title`.

**Now running:** catalogue 2.4.0 everywhere; storefront 1.2.0 in test, 1.1.0 (reads `name`) in production.

**4c · Contract: the provider drops `name`, too early at first** (`make goto STEP=4c`)

```bash
make provider-verify VERSION=2.5.0
```

```
    * consumer version(s) currently deployed to production (1.1.0)
      has a matching body (FAILED)
```

Verification checks **every deployed consumer version**, not just the latest. Storefront 1.1.0 still reads `name` in production, so the build is red and `make deploy … ENV=production` says no. (Test would say yes: only storefront 1.2.0 runs there.) Once the storefront finishes migrating:

```bash
make deploy APP=storefront VERSION=1.2.0 ENV=production
make provider-verify VERSION=2.5.0                                # passes now
make deploy APP=product-catalogue VERSION=2.5.0 ENV=test
make deploy APP=product-catalogue VERSION=2.5.0 ENV=production
```

**In the broker:** storefront 1.2.0 × product-catalogue 2.5.0, green, both in production. The red rows are history; badges belong to versions, not pairs, so the red 1.1.0 × 2.5.0 row never ran anywhere.

![The matrix at the end: storefront 1.2.0 and product-catalogue 2.5.0, green, both in test and production](img/04-act4-matrix-final.png)

**Now running** in test and production: storefront 1.2.0, catalogue 2.5.0.

This demo runs everything by hand on `main`. In real pipelines the same steps run in CI on every branch, triggered by commits and broker webhooks: see the [Pact docs](https://docs.pact.io).

---

[← Back to the README](../README.md)
