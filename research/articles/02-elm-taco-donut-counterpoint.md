# Counterpoint — a response to "The Biggest Problem with Elm"

Adam Forbes

Nov 21, 2019

> **Capture note.** This is Adam Forbes' *response* to Charles Scalfani's
> article (captured as `01-the-biggest-problem-with-elm.md`), not a second
> article of the same name. The file previously carried Scalfani's title, which
> misattributed it. Source: Medium (canonical URL not recorded at capture time —
> re-capture to fill in). Body text is a verbatim text extraction; the Halogen
> and Elm code comparisons survived intact, and the original had no figures.

Uggh. Posts like this are painful to read. On the one hand, I do appreciate the time and thought put into it. Seriously, that’s a long article and must have taken a while to write!

But on the other hand, I basically 100% disagree with the conclusions.

Just in case someone else stumbles across this, let me just add a quick counterpoint. We have a 50,000 LOC Elm 0.19 app in production (with a 55,000 LOC Elixir backend communicating via Websockets to the frontend) and I am the only developer. Yup, just me. We have not had A SINGLE bug on the frontend. And I am continuously making very large changes to the code base!

That is insane, and frankly, I don’t think this would have been remotely possible had I chosen any other path besides Elm. I would need a team to support this amount of code. Elm is amazing. Elm scales really, really well!

I can maybe see from the brief snippets of code how the author’s project might have turned into spaghetti. (If you try to apply the React/Vue pattern of making “components”, your Elm app does indeed turn into a hot mess and fast. In my mind, this is an anti-pattern for Elm, and if you really do need lots of components, they don’t need to talk to each other, and you don’t need to manage global state, don’t use Elm. Use React or Vue.)

If you genuinely do need a limited number of components that really have nothing to do with each other besides the fact that they are on the same page (for example, I just wrote a Chat app that is really separate from our main app) then I’d suggest making entirely separate Elm app, and have them communicate on the backend via ports. Super easy to build and run.

Here’s the thing.

The Elm update event loop is serial because UIs should be updated in a serial event loop! Otherwise, they get out of whack!

If you want to have components update independently, you no longer can be guaranteed of state. If you no longer have a guarantee of state, you have a chaotic app that can break in a non-deterministic fashion. This is like many React/Vue/Etc. apps out there, and why they break a lot, and why so many big sites often require a full reload to get things back in sync.

There is for sure a price you pay for perfection. But to describe Elm as a “small hammer” is maybe a bit patronizing. Elm isn’t a hammer — it’s a juggernaut. It’s like having a team of programmers on your side. It’s the greatest!

My biggest issue with Purescript is that it takes a lot more brainpower to grasp, and frankly just doesn’t look very nice syntactically. It reminds me of Perl with all the $. Take this Purescript for starting an app:

```purescript
main :: Effect Unit
main = HA.runHalogenAff do
 
 body <- HA.awaitBody
let 
 baseUrl = BaseURL “https://conduit.productionready.io"
 logLevel = Dev
currentUser <- liftEffect $ Ref.new Nothing
userBus <- liftEffect Bus.make
liftEffect readToken >>= traverse_ \token -> do
 let requestOptions = { endpoint: User, method: Get }
 res <- liftAff $ request $ defaultRequest baseUrl (Just token) requestOptions
 let u = decodeAt “user” =<< lmap printResponseFormatError res.body
 liftEffect $ Ref.write (hush u) currentUser
let 
 environment :: Env
 environment = { baseUrl, logLevel, userEnv }
 where
 userEnv :: UserEnv
 userEnv = { currentUser, userBus }
rootComponent :: H.Component HH.HTML Router.Query {} Void Aff
 rootComponent = H.hoist (runAppM environment) Router.component
halogenIO <- runUI rootComponent {} body
void $ liftEffect $ matchesWith (parse routeCodec) \old new ->
 when (old /= Just new) do
 launchAff_ $ halogenIO.query $ H.tell $ Router.Navigate new
 
 pure unit
```

(from https://github.com/thomashoneyman/purescript-halogen-realworld/blob/master/src/Main.purs)

vs Elm:

```elm
main =
  Browser.element
    { init = init
    , view = view
    , update = update
    , subscriptions = subscriptions
    }
```

But hey, maybe after a while Purescript starts to look nice!

Eventually, I suspect you’ll end up with the TEA regardless of your starting point — React needs Redux (based on Elm’s TEA), Vue needs Vuex (Based on Elm’s TEA), PureScript needs Redux (based on Elm’s TEA) or some hand-rolled state management engine, e.g. Elm’s TEA.

If I was moving away from Elm, I’d also take a peek at:

Cerebral Docs

The architecture of Cerebral is driven by the goal of giving you insight. Creating a Cerebral application allows you and…

I think the author of Cerebral really gets state & state management. (Again, very much inspired by Elm.)

Anyway, just my two cents. Sorry Elm didn’t work out for you!
