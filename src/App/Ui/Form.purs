-- | DaisyUI fieldset + input — vendor/daisyui/skills/daisyui/components/fieldset.md
module App.Ui.Form
  ( FormConfig
  , InputProps
  , TextareaProps
  , emailField
  , formContainer
  , honeypotField
  , langField
  , submitButton
  , textField
  , textareaField
  ) where

import Prelude

import Data.I18n (Lang, langTag)
import Data.Maybe (Maybe(..))
import DOM.HTML.Indexed.AutocompleteType as Autocomplete
import DOM.HTML.Indexed.ButtonType as ButtonType
import DOM.HTML.Indexed.FormMethod as FormMethod
import DOM.HTML.Indexed.InputType as InputType
import Solid.DOM.HTML as H
import Solid.JSX (JSX, text)

type FormConfig =
  { action :: String
  , method :: FormMethod.FormMethod
  , lang :: Lang
  , honeypotName :: String
  }

type InputProps =
  { id :: String
  , name :: String
  , label :: String
  , required :: Boolean
  , placeholder :: Maybe String
  }

type TextareaProps =
  { id :: String
  , name :: String
  , label :: String
  , rows :: Int
  , required :: Boolean
  , placeholder :: Maybe String
  }

honeypotField :: String -> JSX
honeypotField name =
  H.div { class: "absolute -left-[9999px]", "aria-hidden": true }
    [ H.label { for: ("form-" <> name), class: "label" } [ text "Website" ]
    , H.input
        ( { type: InputType.InputText
          , id: ("form-" <> name)
          , name: name
          , tabIndex: -1
          , autocomplete: Autocomplete.AutocompleteOff
          }
        )
    ]

langField :: Lang -> JSX
langField lang =
  H.input { type: InputType.InputHidden, name: "lang", value: langTag lang }

textField :: InputProps -> JSX
textField = inputFieldWith InputType.InputText

emailField :: InputProps -> JSX
emailField = inputFieldWith InputType.InputEmail

inputFieldWith :: InputType.InputType -> InputProps -> JSX
inputFieldWith typ props =
  H.fieldset { class: "fieldset" }
    [ H.legend { class: "fieldset-legend" } [ text props.label ]
    , case props.placeholder of
        Just ph ->
          H.input
            { type: typ
            , id: props.id
            , name: props.name
            , class: "input"
            , required: props.required
            , placeholder: ph
            }
        Nothing ->
          H.input
            { type: typ
            , id: props.id
            , name: props.name
            , class: "input"
            , required: props.required
            }
    ]

textareaField :: TextareaProps -> JSX
textareaField props =
  H.fieldset { class: "fieldset" }
    [ H.legend { class: "fieldset-legend" } [ text props.label ]
    , case props.placeholder of
        Just ph ->
          H.textarea
            { id: props.id
            , name: props.name
            , rows: props.rows
            , class: "textarea"
            , required: props.required
            , placeholder: ph
            }
            []
        Nothing ->
          H.textarea
            { id: props.id
            , name: props.name
            , rows: props.rows
            , class: "textarea"
            , required: props.required
            }
            []
    ]

submitButton :: String -> JSX
submitButton label =
  H.button { type: ButtonType.ButtonSubmit, class: "btn btn-primary" } [ text label ]

formContainer :: FormConfig -> Array JSX -> JSX
formContainer cfg children =
  H.form { action: cfg.action, method: cfg.method }
    ([ langField cfg.lang, honeypotField cfg.honeypotName ] <> children)
