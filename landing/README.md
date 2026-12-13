# Trego landing page

Static site served by the Render static site `trego-landing` (https://trego-landing.onrender.com). Render publishes this folder as-is on every push to `main`; there is no build step.

- `index.html`: the marketing page.
- `billing/success/`, `billing/cancel/`, `billing/return/`: pages Stripe sends people to after checkout or the billing portal (backend env vars `BILLING_SUCCESS_URL`, `BILLING_CANCEL_URL`, `BILLING_PORTAL_RETURN_URL`). Use the trailing-slash form, for example https://trego-landing.onrender.com/billing/success/.
- Fonts are Inter (SIL Open Font License, see `fonts/OFL.txt`), subset to Latin as WOFF2.
- Screens in `img/` are made from app screenshots with sample data.

The contact address appears in several `mailto:` links. To change it everywhere:

```
sed -i 's/developreachly@gmail.com/NEW_ADDRESS/g' landing/index.html landing/billing/*/index.html landing/privacy/index.html landing/terms/index.html
```

## Privacy policy and terms

`privacy/` and `terms/` hold drafts, marked as drafts on the page and set to noindex. Text in `<mark class="decision">[brackets]</mark>` is a decision for the owner or a lawyer. Remove the draft banner, the brackets and the noindex tag once they're final.
