# Price evidence review

- **What:** a read-only check of our recorded US prices and their sources.
- **Why:** prices and plan names change. Bundle values should stay traceable without silently changing approved offers.
- **When:** daily at 05:47 UTC, or manually from [Review price evidence](https://github.com/dadederk/Sponsored-by-Indies/actions/workflows/price-review.yml). Scheduled runs can be delayed.
- **Publishing:** separate. This check never edits content, refreshes dates or deploys the site.

Recorded evidence → date check → live comparison → summary → maintainer review

## How it works

- Checks approved, priced offers for current and upcoming editions; leaves historical evidence alone.
- Fails seven days before evidence expires, allowing time for review. Evidence over 30 days old or dated in the future also fails.
- Compares exact App Store plan labels or supported structured USD offers with every recorded matching price. Retries temporary network failures.
- Reports **MATCH**, **PROVISIONAL** (maker confirmation pending), **MANUAL** (not automatically verified), or **FAILED**. A passing run does not confirm eligibility or manual sources.

## When it fails

- Open the run summary and affected source. Check the exact US plan, regular price and promotion dates. Review all alternatives for that product, including manual sources.
- Update verified prices, observations and check dates together. Do not substitute a temporary sale for the conference-period regular price.
- If unresolved, keep approved benefits visible without the uncertain dollar estimate. Recalculate the bundle and run the README checks.
- Keep evidence history and maker follow-ups in private planning. Never refresh dates or weaken checks just to make a run pass.

## Run locally

From the repository root:

```sh
swift run --package-path Website --force-resolved-versions SponsoredByIndiesWebsite --check-maintenance
swift run --package-path Website --force-resolved-versions SponsoredByIndiesWebsite --verify-prices
```

Definition: [price-review.yml](price-review.yml). Full content rules: [README](../../README.md#make-changes).
