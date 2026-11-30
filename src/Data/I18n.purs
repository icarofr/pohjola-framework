-- | Internationalization dictionary for Pohjola.
-- |
-- | Single source of truth for all localized user-facing text.
-- | `Dictionary` is a nested record — the `en` instance defines the shape,
-- | and the compiler enforces that `fr` and `pt` have the exact same structure.
module Data.I18n
  ( Dictionary
  , Lang(..)
  , ServiceCopy
  , allLangs
  , defaultLang
  , dict
  , fr
  , htmlLang
  , langTag
  , parseLang
  ) where

import Prelude

import Data.Content (ServiceId(..))
import Data.Maybe (Maybe(..))

-- ============================================================================
-- Language type
-- ============================================================================

data Lang = En | Fr | Pt

derive instance eqLang :: Eq Lang
derive instance ordLang :: Ord Lang

instance showLang :: Show Lang where
  show En = "en"
  show Fr = "fr"
  show Pt = "pt"

langTag :: Lang -> String
langTag En = "en"
langTag Fr = "fr"
langTag Pt = "pt"

-- | The BCP-47 tag for `lang`/`hreflang` attributes. Distinct from `langTag`,
-- | which is the URL segment: Portuguese is `pt` in a path and `pt-BR` in a
-- | document, and using the URL segment for both tells a screen reader and a
-- | crawler the wrong thing.
htmlLang :: Lang -> String
htmlLang En = "en"
htmlLang Fr = "fr"
htmlLang Pt = "pt-BR"

parseLang :: String -> Maybe Lang
parseLang "en" = Just En
parseLang "fr" = Just Fr
parseLang "pt" = Just Pt
parseLang _ = Nothing

allLangs :: Array Lang
allLangs = [ En, Fr, Pt ]

defaultLang :: Lang
defaultLang = En

-- ============================================================================
-- Dictionary type — `en` defines the shape, `fr` and `pt` must match
-- ============================================================================
--
-- Rebuilding for the clean-sheet rebuild (see .scratch/clean-sheet-homepage/):
-- `nav`/`hero`/`services`/`cta`/`seo.homeDescription` are back for `Home`
-- (ticket 02, placeholder copy — ticket 03 writes the real hero/pillar/CTA
-- text). `about`/`contact`/`posts`/`fixtures` stay gone; the old `about`/
-- `guarantees`/`docs` sections return with tickets 04/05/06.

type ServiceCopy =
  { title :: String
  , description :: String
  , actionLabel :: String
  -- | Alt text for the card's illustration. It names what the picture shows,
  -- | which is not the title beside it and not the description under it.
  , imageAlt :: String
  }

type Dictionary =
  { nav ::
      { brand :: String
      , home :: String
      , about :: String
      , guarantees :: String
      , docs :: String
      , contact :: String
      }
  , hero ::
      { eyebrow :: String
      , headline :: String
      , body :: String
      , ctaLabel :: String
      , secondaryLabel :: String
      }
  , services ::
      { sectionEyebrow :: String
      , sectionHeadline :: String
      , sectionIntro :: String
      -- | Localized card copy by service id — pairs with Data.Content.services
      , serviceCopy :: ServiceId -> ServiceCopy
      }
  , cta ::
      { heading :: String
      , body :: String
      , ctaLabel :: String
      }
  , footer ::
      { explore :: String
      , resources :: String
      , github :: String
      , issues :: String
      , inquiryTitle :: String
      , copyright :: String
      }
  , seo ::
      { homeDescription :: String

      , aboutDescription :: String

      , guaranteesDescription :: String

      , docsDescription :: String
      }
  , about ::
      { heading :: String
      , subtitle :: String
      , mission ::
          { heading :: String
          , lead :: String
          , body :: String
          }
      , values ::
          { heading :: String
          , intro :: String
          , items ::
              { one :: { title :: String, description :: String }
              , two :: { title :: String, description :: String }
              , three :: { title :: String, description :: String }
              , four :: { title :: String, description :: String }
              , five :: { title :: String, description :: String }
              , six :: { title :: String, description :: String }
              }
          }
      }
  , guarantees ::
      { heading :: String
      , subtitle :: String
      , lead :: String
      , cards ::
          { one :: { title :: String, description :: String, buttonLabel :: String }
          , two :: { title :: String, description :: String, buttonLabel :: String }
          , three :: { title :: String, description :: String, buttonLabel :: String }
          }
      }
  , docs ::
      { heading :: String
      , subtitle :: String
      , lead :: String
      , itemsHeading :: String
      , itemsIntro :: String
      , items :: Array { title :: String, description :: String }
      }
  , common ::
      { siteTitle :: String
      , darkModeToggle :: String
      , themeLight :: String
      , themeDark :: String
      , themeSystem :: String
      , themeLabel :: String
      , newsletterEmailLabel :: String
      , formSuccess :: String
      , formError :: String
      , formSubscribed :: String
      , error404 :: String
      , error500 :: String
      , navAriaLabel :: String
      , menuLabel :: String
      , langToggleLabel :: String
      , closeSidebarLabel :: String
      , closeMenuLabel :: String
      , closeLabel :: String
      , authorLabel :: String
      , publishedLabel :: String
      , langPt :: String
      , langEn :: String
      , langFr :: String
      , disclaimer :: String
      }
  }

-- ============================================================================
-- Translations
-- ============================================================================

en :: Dictionary
en =
  { nav:
      { brand: "Pohjola"
      , home: "Home"
      , about: "About"
      , guarantees: "Guarantees"
      , docs: "Docs (soon)"
      , contact: "Contact"
      }
  , hero:
      { eyebrow: "PureScript on Bun"
      , headline: "A framework built on guarantees, not conventions"
      , body: "Routes, translations and markup are typed end to end: a missing case, a forgotten word or a mistyped element is a build error, so it never reaches your users, whether a human wrote the code or an AI agent did."
      , ctaLabel: "See the guarantees"
      , secondaryLabel: "View the repository"
      }
  , services:
      { sectionEyebrow: "Why Pohjola"
      , sectionHeadline: "Built to catch mistakes before they ship"
      , sectionIntro: "Three deliberate choices, each backed by a mechanical check, not a style guide."
      , serviceCopy: \sid -> case sid of
          ServiceId "service-1" ->
            { title: "PureScript Type Safety"
            , description: "Total pattern matching, no null, and escaping at one boundary: Solid's value boundary, with the unescaped-HTML prop banned in src/. A route your code doesn't handle is a compile error, not a 3am page."
            , actionLabel: "See the guarantees"
            , imageAlt: "A route value matched exhaustively: every constructor handled, none left to a runtime default"
            }
          ServiceId "service-2" ->
            { title: "Bun-Native Speed"
            , description: "No Node cold start, no module-resolution tax: Bun serves and rebuilds natively. The dev server restarts before you've moved your cursor back to the browser."
            , actionLabel: "Learn more"
            , imageAlt: "One request answered in one pass: a document rendered to a string and sent, with no stream and no fragment branch"
            }
          ServiceId "service-3" ->
            { title: "Solid Rendering, No Router"
            , description: "Pages are typed Solid views rendered to a string on the server and hydrated from the same tree. Navigation is a plain document request, warmed by Speculation Rules instead of a client router."
            , actionLabel: "Learn more"
            , imageAlt: "A link followed as a document request, prefetched on hover, with no client router in between"
            }
          _ -> { title: "", description: "", actionLabel: "", imageAlt: "" }
      }
  , cta:
      { heading: "Start with `make dev`"
      , body: "Clone the repository, run `make dev`, and you have a working page in under a minute, the same pipeline that built this site."
      , ctaLabel: "View the repository"
      }
  , seo:
      { homeDescription: "Pohjola: a type-safe PureScript framework on Bun, where compiler-enforced guarantees keep every route and string correct, including when the code is AI-assisted."
      , aboutDescription: "Why Pohjola exists and the six engineering principles behind it."

      , guaranteesDescription: "What Pohjola mechanically guarantees, and how to verify each claim yourself."

      , docsDescription: "Documentation is coming - see what's planned and what already exists in the repository."
      }
  , footer:
      { explore: "Navigation"
      , resources: "Resources"
      , github: "Source Code"
      , issues: "Bug Tracker"
      , inquiryTitle: "Get in touch"
      , copyright: "© 2026 Pohjola Framework. Open source software."
      }
  , about:
      { heading: "About Pohjola"
      , subtitle: "A type-safe framework built specifically for a world where code also gets written by agents."
      , mission:
          { heading: "Why Pohjola exists"
          , lead: "Pohjola takes its name from Swallow the Sun's Songs from the North: Finnish lore where pohja is both bedrock and the direction North. Most frameworks assume a careful human is writing every line. Pohjola assumes an agent might be, and builds the guardrails accordingly."
          , body: "Pohjola started as the foundation for the author's own apps, then went public because the same problem shows up everywhere: AI-assisted code ships fast and reviews thin. Instead of counting on careful prompts, Pohjola pushes the safety net into the compiler and the policy gate: a mistake either doesn't compile, or fails a mechanical check before it ships. We built it on that ethos: deliberate craft built to survive production."
          }
      , values:
          { heading: "Our principles"
          , intro: "Six choices that shape every decision in this codebase."
          , items:
              { one: { title: "The compiler over the reviewer", description: "A missing case, an unescaped string, a forbidden import, caught by `spago build` and `make gate`, not by whoever happens to review the PR." }
              , two: { title: "Built for agents", description: "The page generator, the typed Solid templates, and the policy gate exist so an agent gets a narrow, checkable path instead of a blank file and good intentions." }
              , three: { title: "Honest about scope", description: "GUARANTEES.md states exactly what's proven and what isn't. A claim with no check next to it doesn't ship." }
              , four: { title: "Bun-native, not Node-adjacent", description: "No compatibility shims. Bun's own primitives (Bun.serve, Bun.sql, Bun.password) are the FFI boundary itself, tamed and explicitly allowlisted." }
              , five: { title: "Small surface, edges filed off", description: "Four pages, one rendered tree, one route table. Depth comes from what each piece proves, not from how many pieces exist." }
              , six: { title: "Built in the open", description: "ADRs, conventions, and eval prompts are part of the repository, not tribal knowledge. Anyone, human or agent, can reconstruct why a decision was made." }
              }
          }
      }
  , guarantees:
      { heading: "Guarantees"
      , subtitle: "Every claim on this page is backed by a check you can run yourself."
      , lead: "If it compiles and CI is green, production doesn't crash. That's not a claim of zero runtime errors in the absolute (this stack still touches effects, FFI boundaries, and a JavaScript runtime), but every clause below is backed by a real, run-it-yourself check, not a promise."
      , cards:
          { one: { title: "No unsafe code paths", description: "Force-unwrapping a Maybe, casting past the type system, and any unapproved FFI module all fail the build in src/. Every handler failure is a typed value too: a missed case is a compile error, not a runtime surprise.", buttonLabel: "View the policy gate" }
          , two: { title: "Locked-down browser surface", description: "Markup is built from typed elements only: the library's one unescaped prop is banned in src/ and fails make gate, so a view cannot punch through the escaping boundary. Security headers and a nonce-based CSP with no unsafe-eval, no strict-dynamic and no unsafe-inline are asserted on every response, and browser interactivity comes from typed signals, with no hand-written onclick strings.", buttonLabel: "View the source" }
          , three: { title: "Proven on every push", description: "Form decoding never throws for any input, a filled honeypot always means a silent success, and make gate, make test, Venom, and Playwright all run in GitHub Actions on every push, not a claim checked once.", buttonLabel: "View the CI config" }
          }
      }
  , docs:
      { heading: "Docs"
      , subtitle: "An honest placeholder while the real documentation gets written."
      , lead: "There's no documentation site yet. This page exists so that's a visible, honest gap instead of a silent one. Until then, the source is the documentation: the ADRs and convention docs live in the repository itself, and the eval prompts double as worked examples."
      , itemsHeading: "What's coming first"
      , itemsIntro: "Six sections already scoped, in the order they'll be written."
      , items:
          [ { title: "Getting started", description: "Clone the repository, run `make dev`, and have a working page in minutes, written up as a real walkthrough, not just this paragraph." }
          , { title: "Page architectures", description: "When a page should be static versus data-backed, and what the template layer actually gives you." }
          , { title: "Conventions", description: "Template contracts, forms, and the chrome checklist: the rules `make gate` already enforces, explained instead of just checked." }
          , { title: "Architecture decisions", description: "The ADR index: why Bun instead of Node, why the view layer has no unescaped-HTML escape hatch, why navigation is a document request, why the CSP is pinned instead of configurable." }
          , { title: "Guarantees, explained", description: "The reasoning behind each guarantee on the previous page, and how to verify it yourself." }
          , { title: "Contributing", description: "How to open an issue, propose an ADR, and where the test suite expects new coverage." }
          ]
      }
  , common:
      { siteTitle: "Pohjola"
      , darkModeToggle: "Toggle dark mode"
      , themeLight: "Light"
      , themeDark: "Dark"
      , themeSystem: "System"
      , themeLabel: "Select theme"
      , newsletterEmailLabel: "Email address"
      , formSuccess: "Thanks! Your message has been received."
      , formError: "Something went wrong, please try again."
      , formSubscribed: "You're subscribed to Pohjola updates!"
      , error404: "Page not found"
      , error500: "Something went wrong"
      , navAriaLabel: "Main navigation"
      , menuLabel: "Open menu"
      , langToggleLabel: "Switch language"
      , closeSidebarLabel: "Close sidebar"
      , closeMenuLabel: "Close menu"
      , closeLabel: "Close"
      , authorLabel: "Author"
      , publishedLabel: "Published"
      , langPt: "Portuguese"
      , langEn: "English"
      , langFr: "French"
      , disclaimer: "A production-grade PureScript framework on Bun."
      }
  }

fr :: Dictionary
fr =
  { nav:
      { brand: "Pohjola"
      , home: "Accueil"
      , about: "À propos"
      , guarantees: "Garanties"
      , docs: "Docs (bientôt)"
      , contact: "Contact"
      }
  , hero:
      { eyebrow: "PureScript sur Bun"
      , headline: "Un framework construit sur des garanties, pas des conventions"
      , body: "Routes, traductions et balisage sont typés de bout en bout : un cas manquant, un mot oublié ou un élément mal nommé est une erreur de compilation, et n'atteint donc jamais vos utilisateurs, qu'elle vienne d'un humain ou d'un agent IA."
      , ctaLabel: "Voir les garanties"
      , secondaryLabel: "Voir le dépôt"
      }
  , services:
      { sectionEyebrow: "Pourquoi Pohjola"
      , sectionHeadline: "Conçu pour intercepter les erreurs avant leur mise en production"
      , sectionIntro: "Trois choix délibérés, chacun vérifié mécaniquement, pas un simple guide de style."
      , serviceCopy: \sid -> case sid of
          ServiceId "service-1" ->
            { title: "Sécurité de typage PureScript"
            , description: "Filtrage total par motif, aucun null, et un échappement à une seule frontière : celle des valeurs de Solid, avec la propriété HTML non échappée interdite dans src/. Une route non gérée par votre code est une erreur de compilation, pas un incident à 3h du matin."
            , actionLabel: "Voir les garanties"
            , imageAlt: "Une valeur de route filtrée de façon exhaustive : chaque constructeur traité, aucun abandonné à un défaut d'exécution"
            }
          ServiceId "service-2" ->
            { title: "Vitesse native Bun"
            , description: "Pas de démarrage à froid façon Node, pas de coût de résolution de modules: Bun sert et recompile nativement. Le serveur de développement redémarre avant que vous n'ayez reposé le curseur sur le navigateur."
            , actionLabel: "En savoir plus"
            , imageAlt: "Une requête traitée en une seule passe : un document rendu en chaîne et envoyé, sans flux ni branche de fragment"
            }
          ServiceId "service-3" ->
            { title: "Rendu Solid, sans routeur"
            , description: "Les pages sont des vues Solid typées, rendues en chaîne sur le serveur et hydratées depuis le même arbre. La navigation reste une requête de document, préchauffée par les Speculation Rules plutôt que par un routeur client."
            , actionLabel: "En savoir plus"
            , imageAlt: "Un lien suivi comme une requête de document, préchargé au survol, sans routeur client entre les deux"
            }
          _ -> { title: "", description: "", actionLabel: "", imageAlt: "" }
      }
  , cta:
      { heading: "Commencez avec `make dev`"
      , body: "Clonez le dépôt, lancez `make dev`, et vous avez une page fonctionnelle en moins d'une minute, le même pipeline qui a construit ce site."
      , ctaLabel: "Voir le dépôt"
      }
  , seo:
      { homeDescription: "Pohjola: un framework PureScript typé sur Bun, où des garanties vérifiées par le compilateur maintiennent chaque route et chaîne correctes, y compris quand le code est assisté par IA."
      , aboutDescription: "Pourquoi Pohjola existe et les six principes d'ingénierie qui le guident."

      , guaranteesDescription: "Ce que Pohjola garantit mécaniquement, et comment vérifier chaque affirmation vous-même."

      , docsDescription: "La documentation arrive - découvrez ce qui est prévu et ce qui existe déjà dans le dépôt."
      }
  , footer:
      { explore: "Navigation"
      , resources: "Ressources"
      , github: "Code source"
      , issues: "Suivi des bugs"
      , inquiryTitle: "Nous écrire"
      , copyright: "© 2026 Pohjola Framework. Logiciel open source."
      }
  , about:
      { heading: "À propos de Pohjola"
      , subtitle: "Un framework typé conçu spécifiquement pour un monde où le code est aussi écrit par des agents."
      , mission:
          { heading: "Pourquoi Pohjola existe"
          , lead: "Pohjola tire son nom de Songs from the North de Swallow the Sun: la mythologie finnoise où pohja est à la fois le socle et la direction du Nord. La plupart des frameworks supposent qu'un humain attentif écrit chaque ligne. Pohjola suppose qu'il pourrait s'agir d'un agent, et construit les garde-fous en conséquence."
          , body: "Pohjola a d'abord servi de socle aux applications de son auteur, puis est devenu public parce que le même problème se retrouve partout : le code assisté par IA avance vite et les relectures s'amincissent. Plutôt que de compter sur des prompts soignés, Pohjola déplace le filet de sécurité vers le compilateur et le contrôle de politique: une erreur ne compile pas, ou échoue à un contrôle mécanique avant d'être livrée. Nous l'avons bâti sur cette exigence: un artisanat délibéré conçu pour tenir en production."
          }
      , values:
          { heading: "Nos principes"
          , intro: "Six choix qui façonnent chaque décision de ce dépôt."
          , items:
              { one: { title: "Le compilateur plutôt que le relecteur", description: "Un cas manquant, une chaîne non échappée, un import interdit, intercepté par `spago build` et `make gate`, pas par qui relit la PR ce jour-là." }
              , two: { title: "Pensé pour les agents", description: "Le générateur de pages, les gabarits Solid typés et le contrôle de politique existent pour offrir à un agent un chemin étroit et vérifiable plutôt qu'un fichier vide et de bonnes intentions." }
              , three: { title: "Honnête sur son périmètre", description: "GUARANTEES.md indique précisément ce qui est prouvé et ce qui ne l'est pas. Une promesse sans contrôle en face n'est pas livrée." }
              , four: { title: "Natif Bun, pas adjacent à Node", description: "Aucune couche de compatibilité. Les primitives de Bun (Bun.serve, Bun.sql, Bun.password) sont la frontière FFI elle-même, maîtrisée et listée explicitement." }
              , five: { title: "Surface réduite, arêtes limées", description: "Quatre pages, un seul arbre rendu, une seule table de routes. La profondeur vient de ce que chaque pièce prouve, pas de leur nombre." }
              , six: { title: "Construit à ciel ouvert", description: "ADRs, conventions et prompts d'évaluation font partie du dépôt, pas d'un savoir informel. Chacun, humain ou agent, peut reconstituer pourquoi une décision a été prise." }
              }
          }
      }
  , guarantees:
      { heading: "Garanties"
      , subtitle: "Chaque affirmation de cette page repose sur un contrôle que vous pouvez lancer vous-même."
      , lead: "Si ça compile et que la CI est verte, la production ne plante pas. Ce n'est pas une promesse de zéro erreur d'exécution dans l'absolu (cette stack touche encore des effets, des frontières FFI et un runtime JavaScript), mais chaque clause ci-dessous s'appuie sur un contrôle réel, que vous pouvez lancer vous-même, pas sur une simple promesse."
      , cards:
          { one: { title: "Aucun chemin de code non sûr", description: "Forcer le déballage d'un Maybe, un cast qui contourne le système de types, ou tout module FFI non approuvé font échouer la compilation dans src/. Chaque échec de handler est aussi une valeur typée: un cas oublié est une erreur de compilation, pas une surprise à l'exécution.", buttonLabel: "Voir le contrôle de politique" }
          , two: { title: "Surface navigateur verrouillée", description: "Le balisage se construit uniquement à partir d'éléments typés : l'unique propriété non échappée de la bibliothèque est interdite dans src/ et échoue à make gate, donc une vue ne peut pas percer la frontière d'échappement. Les en-têtes de sécurité et une CSP à nonce sans unsafe-eval, sans strict-dynamic et sans unsafe-inline sont vérifiés sur chaque réponse, et l'interactivité du navigateur vient de signaux typés, sans aucun onclick écrit à la main.", buttonLabel: "Voir le code source" }
          , three: { title: "Prouvé à chaque push", description: "Le décodage des formulaires ne lève jamais d'exception, un honeypot rempli signifie toujours un succès silencieux, et make gate, make test, Venom et Playwright tournent tous dans GitHub Actions à chaque push, pas une promesse vérifiée une fois.", buttonLabel: "Voir la config CI" }
          }
      }
  , docs:
      { heading: "Documentation"
      , subtitle: "Un espace réservé honnête, le temps d'écrire la vraie documentation."
      , lead: "Il n'existe pas encore de site de documentation. Cette page rend cette lacune visible et honnête plutôt que silencieuse. En attendant, la source fait office de documentation : les ADRs et les docs de convention vivent dans le dépôt lui-même, et les prompts d'évaluation servent d'exemples concrets."
      , itemsHeading: "Ce qui arrive en premier"
      , itemsIntro: "Six sections déjà identifiées, dans l'ordre où elles seront écrites."
      , items:
          [ { title: "Premiers pas", description: "Clonez le dépôt, lancez `make dev`, et obtenez une page fonctionnelle en quelques minutes, présenté comme un vrai guide, pas juste ce paragraphe." }
          , { title: "Architectures de page", description: "Quand choisir une page statique plutôt qu'une page adossée à des données, et ce que la couche de gabarits offre réellement." }
          , { title: "Conventions", description: "Contrats de gabarits, formulaires, checklist de l'habillage: les règles que `make gate` impose déjà, expliquées plutôt que simplement vérifiées." }
          , { title: "Décisions d'architecture", description: "L'index des ADRs : pourquoi Bun plutôt que Node, pourquoi la couche de vue n'a pas d'échappatoire HTML non échappée, pourquoi la navigation est une requête de document, pourquoi la CSP est figée plutôt que configurable." }
          , { title: "Les garanties expliquées", description: "Le raisonnement derrière chaque garantie de la page précédente, et comment le vérifier vous-même." }
          , { title: "Contribuer", description: "Comment ouvrir une issue, proposer un ADR, et où la suite de tests attend une nouvelle couverture." }
          ]
      }
  , common:
      { siteTitle: "Pohjola"
      , darkModeToggle: "Activer le mode sombre"
      , themeLight: "Clair"
      , themeDark: "Sombre"
      , themeSystem: "Système"
      , themeLabel: "Sélectionner le thème"
      , newsletterEmailLabel: "Adresse e-mail"
      , formSuccess: "Merci ! Votre message a bien été reçu."
      , formError: "Une erreur est survenue, veuillez réessayer."
      , formSubscribed: "Vous êtes bien inscrit aux actualités Pohjola !"
      , error404: "Page introuvable"
      , error500: "Une erreur est survenue"
      , navAriaLabel: "Navigation principale"
      , menuLabel: "Ouvrir le menu"
      , langToggleLabel: "Changer de langue"
      , closeSidebarLabel: "Fermer le panneau latéral"
      , closeMenuLabel: "Fermer le menu"
      , closeLabel: "Fermer"
      , authorLabel: "Auteur"
      , publishedLabel: "Publié"
      , langPt: "Portugais"
      , langEn: "Anglais"
      , langFr: "Français"
      , disclaimer: "Un framework PureScript de qualité production sur Bun."
      }
  }

pt :: Dictionary
pt =
  { nav:
      { brand: "Pohjola"
      , home: "Início"
      , about: "Sobre"
      , guarantees: "Garantias"
      , docs: "Docs (em breve)"
      , contact: "Contato"
      }
  , hero:
      { eyebrow: "PureScript no Bun"
      , headline: "Um framework construído sobre garantias, não convenções"
      , body: "Rotas, traduções e marcação são tipadas de ponta a ponta: um caso em falta, uma palavra esquecida ou um elemento mal escrito é um erro de compilação, por isso nunca chega aos seus utilizadores, seja escrito por um humano ou por um agente de IA."
      , ctaLabel: "Ver as garantias"
      , secondaryLabel: "Ver o repositório"
      }
  , services:
      { sectionEyebrow: "Porquê o Pohjola"
      , sectionHeadline: "Feito para apanhar erros antes de irem para produção"
      , sectionIntro: "Três escolhas deliberadas, cada uma verificada mecanicamente, não um simples guia de estilo."
      , serviceCopy: \sid -> case sid of
          ServiceId "service-1" ->
            { title: "Segurança de tipos PureScript"
            , description: "Correspondência de padrões total, sem nulls, e escaping numa única fronteira: a das valores do Solid, com a prop HTML não escapada proibida em src/. Uma rota que o seu código não trata é um erro de compilação, não um incidente às 3 da manhã."
            , actionLabel: "Ver as garantias"
            , imageAlt: "Um valor de rota tratado de forma exaustiva: cada construtor coberto, nenhum entregue a um padrão de execução"
            }
          ServiceId "service-2" ->
            { title: "Velocidade nativa do Bun"
            , description: "Sem arranque a frio à maneira do Node, sem custo de resolução de módulos: o Bun serve e recompila nativamente. O servidor de desenvolvimento reinicia antes de voltar a colocar o cursor no navegador."
            , actionLabel: "Saiba mais"
            , imageAlt: "Um pedido respondido numa só passagem: um documento renderizado para string e enviado, sem fluxo nem ramo de fragmento"
            }
          ServiceId "service-3" ->
            { title: "Renderização Solid, sem router"
            , description: "As páginas são vistas Solid tipadas, renderizadas para string no servidor e hidratadas a partir da mesma árvore. A navegação continua a ser um pedido de documento, pré-aquecido por Speculation Rules em vez de um router cliente."
            , actionLabel: "Saiba mais"
            , imageAlt: "Uma ligação seguida como pedido de documento, pré-carregada ao passar o rato, sem router cliente pelo meio"
            }
          _ -> { title: "", description: "", actionLabel: "", imageAlt: "" }
      }
  , cta:
      { heading: "Comece com `make dev`"
      , body: "Clone o repositório, execute `make dev`, e tem uma página a funcionar em menos de um minuto, o mesmo pipeline que construiu este site."
      , ctaLabel: "Ver o repositório"
      }
  , seo:
      { homeDescription: "Pohjola: um framework PureScript tipado sobre o Bun, onde garantias verificadas pelo compilador mantêm cada rota e string corretas, incluindo quando o código é assistido por IA."
      , aboutDescription: "Porque é que o Pohjola existe e os seis princípios de engenharia por trás dele."

      , guaranteesDescription: "O que o Pohjola garante mecanicamente, e como verificar cada afirmação você mesmo."

      , docsDescription: "A documentação está a chegar - veja o que está planeado e o que já existe no repositório."
      }
  , footer:
      { explore: "Navegação"
      , resources: "Recursos"
      , github: "Código-fonte"
      , issues: "Rastreador de bugs"
      , inquiryTitle: "Fale conosco"
      , copyright: "© 2026 Pohjola Framework. Software open source."
      }
  , about:
      { heading: "Sobre o Pohjola"
      , subtitle: "Um framework tipado feito especificamente para um mundo onde o código também é escrito por agentes."
      , mission:
          { heading: "Porque é que o Pohjola existe"
          , lead: "O Pohjola toma o nome de Songs from the North de Swallow the Sun: o folclore finlandês onde pohja é ao mesmo tempo a base e a direção Norte. A maioria dos frameworks assume que um humano atento escreve cada linha. O Pohjola assume que pode ser um agente, e constrói as proteções em conformidade."
          , body: "O Pohjola começou como a base das próprias aplicações do autor, e tornou-se público porque o mesmo problema aparece em todo o lado: código assistido por IA é escrito depressa e as revisões ficam mais superficiais. Em vez de confiar em prompts cuidadosos, o Pohjola move a rede de segurança para o compilador e para o portão de política: um erro não compila, ou falha numa verificação mecânica antes de ser publicado. Construímo-lo sobre esse ethos: artesanato deliberado construído para aguentar produção."
          }
      , values:
          { heading: "Os nossos princípios"
          , intro: "Seis escolhas que moldam cada decisão neste repositório."
          , items:
              { one: { title: "O compilador em vez do revisor", description: "Um caso em falta, uma string não escapada, um import proibido, apanhados pelo `spago build` e `make gate`, não por quem revê o PR nesse dia." }
              , two: { title: "Pensado para agentes", description: "O gerador de páginas, os modelos Solid tipados e o portão de política existem para dar a um agente um caminho estreito e verificável, em vez de um ficheiro vazio e boas intenções." }
              , three: { title: "Honesto quanto ao alcance", description: "O GUARANTEES.md diz exatamente o que está provado e o que não está. Uma promessa sem uma verificação ao lado não é publicada." }
              , four: { title: "Nativo do Bun, não um substituto do Node", description: "Sem camadas de compatibilidade. As primitivas do Bun (Bun.serve, Bun.sql, Bun.password) são a própria fronteira FFI, controlada e listada explicitamente." }
              , five: { title: "Superfície pequena, arestas limadas", description: "Quatro páginas, uma única árvore renderizada, uma única tabela de rotas. A profundidade vem do que cada peça prova, não de quantas existem." }
              , six: { title: "Construído a céu aberto", description: "ADRs, convenções e prompts de avaliação fazem parte do repositório, não são conhecimento informal. Qualquer pessoa, humana ou agente, pode reconstruir porque é que uma decisão foi tomada." }
              }
          }
      }
  , guarantees:
      { heading: "Garantias"
      , subtitle: "Cada afirmação nesta página assenta numa verificação que pode correr você mesmo."
      , lead: "Se compila e o CI está verde, a produção não cai. Não é uma promessa de zero erros de execução no absoluto (esta stack ainda toca em efeitos, fronteiras FFI e um runtime JavaScript), mas cada cláusula abaixo assenta numa verificação real, que pode correr você mesmo, não numa simples promessa."
      , cards:
          { one: { title: "Nenhum caminho de código inseguro", description: "Forçar o desembrulho de um Maybe, um cast que contorna o sistema de tipos, ou qualquer módulo FFI não aprovado fazem falhar a compilação em src/. Cada falha de handler também é um valor tipado: um caso esquecido é um erro de compilação, não uma surpresa em produção.", buttonLabel: "Ver o portão de política" }
          , two: { title: "Superfície do navegador fechada", description: "A marcação constrói-se apenas com elementos tipados: a única prop não escapada da biblioteca está proibida em src/ e falha no make gate, por isso uma vista não consegue furar a fronteira de escaping. Cabeçalhos de segurança e uma CSP com nonce sem unsafe-eval, sem strict-dynamic e sem unsafe-inline são verificados em cada resposta, e a interatividade do navegador vem de sinais tipados, sem nenhum onclick escrito à mão.", buttonLabel: "Ver o código-fonte" }
          , three: { title: "Provado a cada push", description: "A descodificação de formulários nunca gera exceções, um honeypot preenchido significa sempre sucesso silencioso, e make gate, make test, Venom e Playwright correm todos no GitHub Actions a cada push, não é uma promessa verificada uma vez.", buttonLabel: "Ver a config de CI" }
          }
      }
  , docs:
      { heading: "Documentação"
      , subtitle: "Um espaço reservado honesto, enquanto a documentação real é escrita."
      , lead: "Ainda não existe um site de documentação. Esta página torna essa lacuna visível e honesta, em vez de silenciosa. Até lá, o código-fonte serve de documentação: os ADRs e os documentos de convenção vivem no próprio repositório, e os prompts de avaliação funcionam como exemplos práticos."
      , itemsHeading: "O que vem primeiro"
      , itemsIntro: "Seis secções já identificadas, pela ordem em que serão escritas."
      , items:
          [ { title: "Primeiros passos", description: "Clone o repositório, execute `make dev`, e tenha uma página a funcionar em minutos, escrito como um guia real, não apenas este parágrafo." }
          , { title: "Arquiteturas de página", description: "Quando usar uma página estática em vez de uma apoiada em dados, e o que a camada de modelos realmente oferece." }
          , { title: "Convenções", description: "Contratos de modelos, formulários, a checklist do chrome: as regras que o `make gate` já impõe, explicadas em vez de apenas verificadas." }
          , { title: "Decisões de arquitetura", description: "O índice de ADRs: porque Bun em vez de Node, porque a camada de vista não tem escape de HTML não escapado, porque a navegação é um pedido de documento, porque a CSP é fixa em vez de configurável." }
          , { title: "As garantias, explicadas", description: "O raciocínio por trás de cada garantia da página anterior, e como a verificar você mesmo." }
          , { title: "Contribuir", description: "Como abrir uma issue, propor um ADR, e onde a suite de testes espera nova cobertura." }
          ]
      }
  , common:
      { siteTitle: "Pohjola"
      , darkModeToggle: "Alternar modo escuro"
      , themeLight: "Claro"
      , themeDark: "Escuro"
      , themeSystem: "Sistema"
      , themeLabel: "Selecionar tema"
      , newsletterEmailLabel: "Endereço de e-mail"
      , formSuccess: "Obrigado! A sua mensagem foi recebida."
      , formError: "Algo correu mal, tente novamente."
      , formSubscribed: "Está subscrito às atualizações do Pohjola!"
      , error404: "Página não encontrada"
      , error500: "Algo correu mal"
      , navAriaLabel: "Navegação principal"
      , menuLabel: "Abrir menu"
      , langToggleLabel: "Mudar de idioma"
      , closeSidebarLabel: "Fechar barra lateral"
      , closeMenuLabel: "Fechar menu"
      , closeLabel: "Fechar"
      , authorLabel: "Autor"
      , publishedLabel: "Publicado"
      , langPt: "Português"
      , langEn: "Inglês"
      , langFr: "Francês"
      , disclaimer: "Um framework PureScript de nível de produção sobre Bun."
      }
  }

-- | Select the dictionary for a given language
dict :: Lang -> Dictionary
dict En = en
dict Fr = fr
dict Pt = pt
