[← Back to the README](../README.md)

# Walkthrough

Every step of the demo: the commands, their output, and what to look at in the broker. Run the commands yourself, act by act and in order, starting with `make reset`; or let `make demo` run them for you. Each act builds on the previous one. You never edit code: `make goto STEP=…` applies each change, and the diffs here only show what changed (full patches in [scenarios](../scenarios/README.md)).

Versions are readable numbers here so the broker tells the story; real pipelines use the git SHA and branch. `make reset` starts over.

Pact is **consumer-driven**: the storefront (consumer) writes down what it needs from the catalogue (provider), and the catalogue proves it delivers. That list is the contract; Pact calls it a *pact*. Each act ends with what runs where.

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

The test runs the storefront's real `CatalogueClient` against a stand-in catalogue that answers exactly that. If it passes, the contract is written and published:

```bash
make consumer-publish VERSION=1.0.0
```

```
✅ Created storefront version 1.0.0 with branch main
Pact successfully published for storefront version 1.0.0 and provider product-catalogue.
```

**In the broker:** one row, storefront → product-catalogue, not verified yet. The document icon shows the pact as readable API documentation.

![The pact is published but not verified yet](img/01-published-unverified.png)

**2. The provider verifies.** The catalogue's verification test gets the contract from the broker, sends each request to the real catalogue, and checks the answers:

```bash
make provider-verify VERSION=2.0.0
```

```
Verifying a pact between storefront (1.0.0) and product-catalogue [PENDING]
  Given product p-1001 exists
  a request for product p-1001
      has status code 200 (OK)
      has a matching body (OK)
  Given product p-9999 does not exist
  a request for product p-9999
      has status code 404 (OK)
      has a matching body (OK)
```

`[PENDING]` means this contract has never passed before; Act 3a shows why that matters. The result goes to the broker: storefront 1.0.0 and catalogue 2.0.0 work together.

**3. Deploy, through the gate.** Before every deploy, `make deploy` asks the broker `can-i-deploy`; only a yes goes ahead, and the broker records it. The storefront tries `test` first:

```bash
make deploy APP=storefront VERSION=1.0.0 ENV=test
```

```
There is no verified pact between version 1.0.0 of storefront and a version of product-catalogue
currently in test (no version is currently recorded as deployed/released in this environment)

❌ Computer says no ¯\_(ツ)_/¯
```

(make adds `Error 1`: the "no" stops the command, as it would stop a pipeline.)

The storefront depends on the catalogue, and there is no catalogue in `test` yet, so the storefront can't deploy there.

The catalogue doesn't depend on any other app, and there is no storefront in `test` it could break, so it can deploy. **Catalogue first, then storefront:**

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

The catalogue adds a `description`:

```diff
-    inStock: Boolean
+    inStock: Boolean,
+    description: String
```

```bash
make goto STEP=2a                                               # the code change
make provider-verify VERSION=2.1.0                              # passes
make deploy APP=product-catalogue VERSION=2.1.0 ENV=test        # yes
make deploy APP=product-catalogue VERSION=2.1.0 ENV=production  # yes
```

Extra fields are fine, because the storefront ignores them. This time the gate also had a storefront to check against, in both environments.

**Now running** in test and production: storefront 1.0.0, catalogue 2.1.0.

## Act 2b · The provider renames a field: blocked

*The catalogue renames a field the storefront uses → verification fails → the gate blocks the deploy.*

The catalogue renames `name` to `title`. It compiles and its own tests would likely pass, but the storefront still reads `name`.

```diff
-    name: String,
+    title: String,
```

```bash
make goto STEP=2b
make provider-verify VERSION=2.2.0
```

```
      has a matching body (FAILED)

    1.1) body: $ Actual map is missing the following keys: name
```

Verification fails, names the missing field and turns the catalogue's build red. Normally that stops it here, but we try to deploy anyway to show the gate also says no:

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

The rename itself isn't wrong, the order is, so undo it; Act 4 does it safely:

```bash
make goto STEP=2a
```

**Now running:** unchanged.

## Act 3a · The consumer needs something new, and ships first: blocked

*The storefront asks for a new field → the catalogue doesn't have it → the storefront is blocked, the catalogue isn't.*

The storefront wants to show product images, so it now needs an `imageUrl`. Its pact test passes, because the stand-in catalogue returns whatever the contract says:

```diff
           .booleanType("inStock", true)
+          .stringType("imageUrl", "/images/moon-lamp.png")
```

The catalogue's code didn't change, so nothing would check the new contract. In real life the broker triggers the catalogue's verification with a **webhook**; here we run it by hand, for the catalogue version in test and production (2.1.0):

```bash
make goto STEP=3a
make consumer-publish VERSION=1.1.0
make provider-verify VERSION=2.1.0
```

```
Verifying a pact between storefront (1.1.0) and product-catalogue [PENDING]
```

The new contract fails because the catalogue has no `imageUrl`. The catalogue's build still stays green (sbt shows `Skipped 1`): a contract that has never passed is **pending** and doesn't fail the build. The failure is recorded though, so the storefront is blocked:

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

The catalogue team sees in the broker what the storefront needs, and adds `imageUrl`:

```bash
make goto STEP=3b
make provider-verify VERSION=2.3.0                                # both pacts pass
make deploy APP=product-catalogue VERSION=2.3.0 ENV=test          # yes
make deploy APP=storefront        VERSION=1.1.0 ENV=test          # yes, now
make deploy APP=product-catalogue VERSION=2.3.0 ENV=production    # yes
make deploy APP=storefront        VERSION=1.1.0 ENV=production    # yes
```

The old storefront ignores the new field, and the new storefront doesn't need rebuilding: it just asks the gate again.

**Now running** in test and production: storefront 1.1.0, catalogue 2.3.0.

## Act 4 · The rename done properly: expand, migrate, contract

*The catalogue sends old and new (expand) → the storefront switches to new (migrate) → the catalogue drops old (contract).*

The same rename as Act 2b, in three small releases.

```mermaid
flowchart LR
    A["4a · EXPAND<br/>catalogue 2.4.0<br/>sends name AND title"] --> B["4b · MIGRATE<br/>storefront 1.2.0<br/>reads title"] --> C["4c · CONTRACT<br/>catalogue 2.5.0<br/>sends only title"]
```

**4a · Expand: the catalogue sends both**

```diff
-    name: String,
+    title: String,
 ...
+      // DEPRECATED: still sent while any deployed consumer reads "name". Remove in the contract phase.
+      .add("name", product.title.asJson)
```

```bash
make goto STEP=4a
make provider-verify VERSION=2.4.0
make deploy APP=product-catalogue VERSION=2.4.0 ENV=test
make deploy APP=product-catalogue VERSION=2.4.0 ENV=production
```

The storefront still reads `name`, so nothing breaks.

**4b · Migrate: the storefront switches to `title`**

```diff
-          .stringType("name", "Moon Lamp")
+          .stringType("title", "Moon Lamp")
```

```bash
make goto STEP=4b
make consumer-publish VERSION=1.2.0
make provider-verify VERSION=2.4.0       # the webhook, by hand
make deploy APP=storefront VERSION=1.2.0 ENV=test
```

The new contract passes straight away: catalogue 2.4.0 already sends `title`.

**Now running:** catalogue 2.4.0 everywhere; storefront 1.2.0 in test, 1.1.0 (reads `name`) in production.

**4c · Contract: the catalogue drops `name`, too early at first**

```bash
make goto STEP=4c
make provider-verify VERSION=2.5.0
```

```
    * consumer version(s) currently deployed to production (1.1.0)
      has a matching body (FAILED)
```

Too early: the storefront in production (1.1.0) still reads `name`, and verification checks **every deployed storefront version**, so it fails and production says no. (Test would say yes: only the new storefront runs there.)

```bash
make deploy APP=product-catalogue VERSION=2.5.0 ENV=production   # no
```

First the storefront finishes its switch:

```bash
make deploy APP=storefront VERSION=1.2.0 ENV=production
make provider-verify VERSION=2.5.0                                # passes now
make deploy APP=product-catalogue VERSION=2.5.0 ENV=test
make deploy APP=product-catalogue VERSION=2.5.0 ENV=production
```

**In the broker:** storefront 1.2.0 × product-catalogue 2.5.0, green, both in production. The red rows are earlier attempts; those versions never ran together.

![The matrix at the end: storefront 1.2.0 and product-catalogue 2.5.0, green, both in test and production](img/04-act4-matrix-final.png)

**Now running** in test and production: storefront 1.2.0, catalogue 2.5.0.

This demo runs everything by hand on `main`. In real pipelines the same steps run in CI on every branch, triggered by commits and broker webhooks: see the [Pact docs](https://docs.pact.io).

---

[← Back to the README](../README.md)
