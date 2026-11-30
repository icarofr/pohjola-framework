-- | Form page — DaisyUI fieldset inputs via App.Ui.Form (templates only).
module App.Ui.Templates.Form
  ( renderForm
  ) where

import Prelude

import App.Ui.Container as Container
import App.Ui.Form as UiForm
import App.Ui.Templates.Contract as Contract
import App.Ui.Templates.PageHeader as PageHeader
import App.Ui.Templates.Types (FormField(..), FormSlots)
import Data.I18n (Lang)
import Data.Maybe (Maybe(..))
import Data.Route (Route)
import DOM.HTML.Indexed.FormMethod as FormMethod
import Solid.DOM.HTML as H
import Solid.JSX (JSX)

renderForm :: Lang -> Route -> FormSlots -> JSX
renderForm lang route slots =
  H.section
    { class: "py-16 sm:py-20"
    , "data-template": Contract.formPage
    }
    [ Container.container Container.ContainerW2xl "px-4 sm:px-6"
        [ PageHeader.render lang route
            ( PageHeader.pageHeaderSlots slots.title slots.subtitle slots.breadcrumbs
            )
        , H.div { class: "mt-12" }
            [ UiForm.formContainer
                { action: slots.action
                , method: FormMethod.POST
                , lang
                , honeypotName: "website"
                }
                ( map renderField slots.fields
                    <> [ UiForm.submitButton slots.submitLabel ]
                )
            ]
        ]
    ]

renderField :: FormField -> JSX
renderField = case _ of
  FormText field ->
    UiForm.textField
      { id: field.name
      , name: field.name
      , label: field.label
      , required: field.required
      , placeholder: Nothing
      }
  FormEmail field ->
    UiForm.emailField
      { id: field.name
      , name: field.name
      , label: field.label
      , required: field.required
      , placeholder: Nothing
      }
  FormTextarea field ->
    UiForm.textareaField
      { id: field.name
      , name: field.name
      , label: field.label
      , rows: field.rows
      , required: field.required
      , placeholder: Nothing
      }
