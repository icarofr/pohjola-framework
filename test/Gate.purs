-- | Fast policy gate runner (make gate).
module Test.Gate where

import Prelude

import Effect (Effect)
import Test.Policy.Canary as Canary
import Test.Policy.GateSpec as GateSpec
import Test.Spec (describe)
import Test.Spec.Reporter (consoleReporter)
import Test.Spec.Runner.Node (runSpecAndExitProcess)

main :: Effect Unit
main =
  runSpecAndExitProcess [ consoleReporter ]
    ( describe "Policy gate"
        do
          GateSpec.gateSpec
          Canary.canarySpec
    )
