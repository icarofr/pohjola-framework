-- | Keep the scroll position across a language switch (the `data-keep-scroll`
-- | contract the Datastar router had).
-- |
-- | ## The distinction
-- |
-- | A forward navigation is a new page and belongs at the top. A locale switch
-- | is the *same view in another language*: same route, same content, same
-- | place in the document. The browser cannot tell them apart — both are a
-- | `GET` of a new document — so it does the correct thing for the first case
-- | and the wrong thing for the second, scrolling to the top.
-- |
-- | ADR-021 says scroll is the browser's on a document swap, and that stays
-- | true: this does not take over `history.scrollRestoration` or implement
-- | restoration. It reacts to one specific intent, expressed in markup by
-- | `data-keep-scroll` on the link that was clicked.
-- |
-- | ## How it works
-- |
-- | A capture-phase `click` listener sees the anchor before the navigation
-- | starts and records `window.scrollY` under the destination URL. On the next
-- | document, if the entry point matches the URL just recorded and the flag is
-- | live, it scrolls back to that offset instead of the top.
-- |
-- | `sessionStorage` and not `history.state`: the value belongs to the
-- | navigation that is happening, and the new document's own `history` entry is
-- | the browser's to write. Writing it here would be exactly the history
-- | ownership ADR-021 removed.
-- |
-- | The offset is clamped to the new document's height, so a language whose
-- | copy is shorter lands at its own end rather than scrolling to nothing.
-- |
-- | ## Why a scroll, not a CSS trick
-- |
-- | `overflow-anchor` and friends only stop the browser *adjusting* a scroll; it
-- | cannot re-apply a position it has never seen. This is one `scrollTo` on
-- | load, and nothing else.
-- | ## Contract
-- |
-- | The marker and the key are compile-time constants, and `ContractSpec`
-- | asserts both reach the document, so the reader and the writer cannot drift
-- | apart silently. The rationale is ADR-027.
module App.Layout.LangScroll
  ( langScrollScript
  , langScrollBody
  , keepScrollAttr
  , keepScrollKey
  ) where

import Prelude

import App.Layout.Head (inlineScript)
import Solid.JSX (JSX)

-- | The marker the language anchors carry. Read by the script below, and
-- | asserted by `test/ContractSpec.purs` so it cannot drift from the reader.
keepScrollAttr :: String
keepScrollAttr = "data-keep-scroll"

-- | The `sessionStorage` key the pending offset lives under.
keepScrollKey :: String
keepScrollKey = "__pohjola_keep_scroll"

-- | The client script, inlined and nonced. Constant body, so it belongs to the
-- | closed set `App.Layout.Head.inlineScript` documents (ADR-003).
langScrollBody :: String
langScrollBody =
  ";(function(){try{"
    <> "var K="
    <> quote keepScrollKey
    <> ";"
    <> "var A="
    <> quote keepScrollAttr
    <> ";"
    <> "document.addEventListener('click',function(e){"
    <> "var t=e.target;if(!t||!t.closest)return;"
    <> "var a=t.closest('a['+A+']');if(!a||!a.href)return;"
    <> "try{sessionStorage.setItem(K,JSON.stringify({href:a.href,y:Math.round(window.scrollY)}))}catch(_){ }"
    <> "},true);"
    <> "var stored=null;try{stored=sessionStorage.getItem(K)}catch(_){ }"
    <> "if(!stored)return;"
    <> "try{sessionStorage.removeItem(K)}catch(_){ }"
    <> "var saved=null;try{saved=JSON.parse(stored)}catch(_){return}"
    <> "if(!saved||saved.href!==location.href)return;"
    <> "function go(){var max=document.documentElement.scrollHeight-window.innerHeight;"
    <> "window.scrollTo({top:Math.max(0,Math.min(saved.y,max)),left:0,behavior:'instant'})}"
    <> "go();"
    <> "if(document.readyState==='complete'){go();return}"
    <> "window.addEventListener('load',function(){go();setTimeout(go,0)}, {once:true});"
    <> "}catch(_){ }})();"

-- | `keepScrollAttr` and `keepScrollKey` are compile-time constants, so
-- | interpolating them cannot inject: both are alphanumeric plus `-_`.
quote :: String -> String
quote s = "'" <> s <> "'"

-- | The nonced `<script>` for the document tail.
langScrollScript :: String -> JSX
langScrollScript nonce = inlineScript nonce langScrollBody
