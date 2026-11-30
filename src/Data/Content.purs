-- | Site content — single source of truth for non-textual domain data.
-- |
-- | Book-aligned: newtypes for type safety, domain types for clarity.
-- | Localized copy lives in Data.I18n — Content holds metadata only.
module Data.Content where

import Prelude

import Data.Newtype (class Newtype)

-- ============================================================================
-- Newtypes for type safety (book pattern: wrap primitives to prevent errors)
-- ============================================================================

newtype Price = Price Int -- in whole units (euros, cents, etc.)

derive instance newtypePrice :: Newtype Price _
derive newtype instance showPrice :: Show Price
derive newtype instance eqPrice :: Eq Price
derive newtype instance ordPrice :: Ord Price

newtype ServiceId = ServiceId String

derive instance newtypeServiceId :: Newtype ServiceId _
derive newtype instance showServiceId :: Show ServiceId
derive newtype instance eqServiceId :: Eq ServiceId

-- ============================================================================
-- Constants — replace with your site's values
-- ============================================================================

-- | GitHub repository URL
bookingUrl :: String
bookingUrl = "https://github.com/icarofr/pohjola-framework"

-- | Where the shell's "Contact" / "Inquiry" links send a visitor.
-- |
-- | A framework checkout has no site of its own, so this points at the repo.
-- | An app overrides it with its own destination — a WhatsApp deep link, a
-- | mailto, a contact route — and every place the shell offers to get in touch
-- | picks it up from here rather than hardcoding a phone number in the chrome.
contactHref :: String
contactHref = bookingUrl <> "/issues"

-- | Link to a specific file at the repo's default branch — for guarantee
-- | cards that back a claim with the actual code/config enforcing it, not
-- | just the repo root.
repoFileUrl :: String -> String
repoFileUrl path = bookingUrl <> "/blob/master/" <> path

-- | GitHub Issues — backs the footer's "Bug Tracker" link.
issuesUrl :: String
issuesUrl = bookingUrl <> "/issues"

-- | Backs "No unsafe code paths" — the module `make gate`'s policy scan
-- | reads (see docs/GUARANTEES.md rows 1-3).
policyGateUrl :: String
policyGateUrl = repoFileUrl "src/Policy/Contract.purs"

-- | Backs "Locked-down browser surface" — the one module allowed to emit an
-- | inline `<script>` body, every one from a constant in this repo and carrying
-- | a per-request nonce (docs/GUARANTEES.md rows 4 and 11; ADR-017). It is the
-- | counterpart to `policyGateUrl`: the gate bans the unescaped-HTML prop, and
-- | this file is the narrow, nonce-mediated path that replaces it.
htmlSourceUrl :: String
htmlSourceUrl = repoFileUrl "src/App/Layout/Head.purs"

-- | Backs "Proven on every push" — matches docs/GUARANTEES.md row 19's own
-- | "Verify with" column exactly.
ciConfigUrl :: String
ciConfigUrl = repoFileUrl ".github/workflows/ci.yml"

-- ============================================================================
-- Domain types
-- ============================================================================

-- | Service metadata only — title/description come from Data.I18n (serviceCopy).
type Service =
  { id :: ServiceId
  , price :: Price
  , imageUrl :: String
  , imageWidth :: Int
  , imageHeight :: Int
  }

type SiteInfo =
  { title :: String
  , themeColor :: String
  }

-- ============================================================================
-- Site content
-- ============================================================================

siteInfo :: SiteInfo
siteInfo =
  { title: "Pohjola"
  , themeColor: "#059669"
  }

-- | Fixed-arity, matching App.Ui.Templates.Types.FeatureTriple — a 4th
-- | service is a type change (a new field), not an array append, so a
-- | length mismatch can't compile. Add a service id here, a serviceCopy
-- | case in each language (Data.I18n), and a field name below to keep
-- | parity; the compiler forces the third.
type ServiceTriple = { one :: Service, two :: Service, three :: Service }

services :: ServiceTriple
services =
  { one:
      { id: ServiceId "service-1"
      , price: Price 0
      , imageUrl: "/images/service-1.svg"
      , imageWidth: 400
      , imageHeight: 300
      }
  , two:
      { id: ServiceId "service-2"
      , price: Price 0
      , imageUrl: "/images/service-2.svg"
      , imageWidth: 400
      , imageHeight: 300
      }
  , three:
      { id: ServiceId "service-3"
      , price: Price 0
      , imageUrl: "/images/service-3.svg"
      , imageWidth: 400
      , imageHeight: 300
      }
  }
