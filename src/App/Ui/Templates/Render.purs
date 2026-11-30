-- | The template dispatch — the one place a `PageTemplate` becomes `Html`
-- | (ADR-017).
-- |
-- | Every page the server serves goes through `renderPage`. A template that is
-- | in the algebra but not here fails to compile, because the match is total:
-- | adding a constructor to `PageTemplate` is a compile error in this module
-- | rather than a page that silently renders nothing.
-- |
-- | `App.Features.*.View` turns a `Route` into slots. Those two functions are
-- | the whole dispatch: a route decides *which* slots, this decides *how* they
-- | render. A new feature therefore has one case in `App.Page.renderRoute` and
-- | one slot set in its own `View`, both of which the compiler enforces.
-- |
-- | The shell used to be applied here, which meant the document chrome was a
-- | parameter of the page renderer. It is now the document's concern:
-- | `App.Layout.Document` renders `App.Layout.Shell.siteShell` around the body,
-- | and `App.Browser.Entry` hydrates that same shell (ADR-017), so a template
-- | returns the page body and nothing else. One body, one shell, one tree —
-- | there is no second response shape to keep in step.
module App.Ui.Templates.Render
  ( renderPage
  , renderPageBody
  ) where

import App.Html (Html)
import App.Ui.Templates.Article as Article
import App.Ui.Templates.Editorial as Editorial
import App.Ui.Templates.Feed as Feed
import App.Ui.Templates.Form as FormTemplate
import App.Ui.Templates.Hub as Hub
import App.Ui.Templates.Landing as Landing
import App.Ui.Templates.Notice as Notice
import App.Ui.Templates.Schedule as Schedule
import App.Ui.Templates.Types (PageTemplate(..))
import Data.I18n (Lang)
import Data.Route (Route)

-- | The template dispatch. `renderPage` and `renderPageBody` are the same
-- | function, kept as two names because the retired transport had two callers
-- | (one wanting the body alone, one wanting it wrapped). With the shell in
-- | `App.Layout.Document`, every caller wants the body.
renderPage :: Lang -> Route -> PageTemplate -> Html
renderPage = renderPageBody

renderPageBody :: Lang -> Route -> PageTemplate -> Html
renderPageBody lang route = case _ of
  Landing slots ->
    Landing.renderLanding slots
  Editorial slots ->
    Editorial.renderEditorial lang route slots
  Hub slots ->
    Hub.renderHub lang route slots
  Feed slots ->
    Feed.renderFeed lang route slots
  Schedule slots ->
    Schedule.renderSchedule lang route slots
  Article slots ->
    Article.renderArticle lang route slots
  Form slots ->
    FormTemplate.renderForm lang route slots
  Notice slots ->
    Notice.renderNotice lang route slots
