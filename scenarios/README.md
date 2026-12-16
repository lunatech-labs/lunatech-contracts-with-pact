# Demo scenarios

Each patch is one code change from the [walkthrough](../docs/walkthrough.md). You can make the change by hand (the walkthrough shows each diff), or let `make goto STEP=<step>` apply it.

| Step | Patch | Who | Change | Expected outcome |
|---|---|---|---|---|
| 2a | `2a-provider-adds-description.patch` | provider | adds `description` | verify ✅, deploy ✅ |
| 2b | `2b-provider-renames-name-to-title.patch` | provider | renames `name` → `title` | verify ❌, deploy ❌ |
| 3a | `3a-consumer-needs-image-url.patch` | consumer | expects `imageUrl` | provider verify passes (pending), consumer deploy ❌ |
| 3b | `3b-provider-adds-image-url.patch` | provider | adds `imageUrl` | verify ✅, both deploy ✅ |
| 4a | `4a-provider-expand-title.patch` | provider | sends `title` **and** `name` | verify ✅, deploy ✅ |
| 4b | `4b-consumer-migrate-to-title.patch` | consumer | reads `title` | verify ✅, deploy ✅ |
| 4c | `4c-provider-contract-drop-name.patch` | provider | sends only `title` | ❌ while an old storefront is in production, ✅ after |

Steps build on each other: `2a → 3a → 3b → 4a → 4b → 4c`. Step 2b is a dead end, applied only when you ask for it.

```bash
make goto STEP=3b     # code as it is after step 3b, from wherever you are
make goto STEP=start  # back to the original code
```

`scripts/goto.sh` records the applied patches in `.demo-state` and undoes them in reverse order before applying new ones. If you edited the code by hand, it stops with a clear message instead of guessing.
