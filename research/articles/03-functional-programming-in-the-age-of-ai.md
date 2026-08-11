# Functional Programming in the Age of AI

Generative Ai Tools
AI
Functional Programming
Programming
Purescript

Charles Scalfani

Apr 29, 2026

> **Capture note.** Source: Medium (canonical URL not recorded at capture time —
> re-capture to fill in). Body text and all PureScript code blocks appear
> complete; no omissions identified.

I wrote a book about Functional Programming. A very long book.

And if I’m being honest, the AI tools we have today have changed how I think
about the book.

Not because Functional Programming is less important now.

Quite the opposite. It may be more important than ever.

But the reason has changed.

For years, the argument for Functional Programming was that it helped
programmers write better code. Fewer bugs. Fewer side effects. Better
composition. Better reuse. Better reasoning.

All of that is still true. But AI has changed the game. AI can write code now.

Sometimes good code. Sometimes bad code.

Sometimes code that looks good until you realize it misunderstood the problem
completely.

And that changes the central question.

The question is no longer:

How do we write all this code?

The question is:

How do we make sure all this generated code is built on the right model of the
problem?

That is where Functional Programming becomes very interesting.

## AI Makes Code Cheap

AI has made code generation cheap.

You describe a feature and AI can produce a first draft in seconds.

Need a parser? Done. Need a REST endpoint? Done.

Need tests? Done. Need a React component? Done.

Need a database migration? Done. Need a validation function? Done.

Done. Done. Done.

This feels magical. Until it doesn’t.

Because the hard part of software was never just typing the code.

The hard part was understanding the problem.

The hard part was knowing what states are valid.

The hard part was knowing what should be impossible.

The hard part was knowing which errors matter.

The hard part was knowing where side effects belong.

The hard part was knowing when the code technically works but the model is
wrong.

AI can generate code quickly. But it can also generate confusion quickly. And
now we have a new problem.

Before AI, we had to write the code. After AI, we have to review the code —
code we did not write.

That sounds easier. It’s not. In fact, in some ways it’s actually harder.

## The Problem With “Just Generate the Code”

Let’s say we ask AI to build a payment feature.

It might create something like this:

```purescript
type Payment =
  { status :: String
  , authorizationId :: Maybe String
  , captureId :: Maybe String
  , failureReason :: Maybe String
  }
```

At first glance, this seems reasonable.

We have a payment with a status. It may have an authorization id. It may have
a capture id. It may have a failure reason.

So, what’s the problem?

The problem is that this model allows nonsense:

```purescript
{ status: "captured"
, authorizationId: Nothing
, captureId: Nothing
, failureReason: Just "card declined"
}
```

This payment is captured.

But it has no capture id. And it failed.

But it was captured. And there’s no authorization.

What is this thing? Who knows.

The compiler doesn’t know. The AI doesn’t know.

And now some poor human has to figure it out during a code review.

This is the danger.

AI didn’t fail to model the domain. It modeled the domain accidentally.

And accidental models are dangerous.

## AI Will Always Create a Model

This is an important point.

Even if you don’t ask AI to create a data model, it will create one anyway.

It will hide the model inside the implementation.

The model will show up as:

status strings
boolean flags
nullable fields
optional properties
loosely typed IDs
default cases
catch-all branches
ad hoc validation
implicit state transitions

And because the model is hidden inside the code, you won’t review it directly.

You’ll review behavior. That’s much harder.

Because now you have to ask:

Is the model right?
Are the states valid?
Are the transitions legal?
Are the errors represented correctly?
Are the effects in the right place?
Are the tests meaningful?
Did AI invent a business rule?
Did AI forget a business rule?
Did AI make an impossible state possible?

That’s too much.

The model should be reviewed first. The code should come later.

## Model First, Program Second

This is the rule:

Never let AI write the program before it has modeled the problem.

That may be the most important rule for AI-assisted software development.

Because once AI starts generating implementation, it becomes very easy for the
model to be whatever makes the implementation convenient.

Need to make the code compile? Change a type to a string.

Need to handle a missing value? Add Maybe.

Need to support a weird case? Add a boolean.

Need to get past a type error? Cast it.

Need to avoid an exhaustiveness error? Add a default branch.

Need to make the tests pass? Change the test.

AI is very good at getting to the next step. But the next step is not always
the right step.

Sometimes the right thing to do is stop and fix the model.

## The Model Is the Understanding

We often talk about prompts as if they are the most important input to AI.

But in software, the most important prompt is not the English sentence we type
into a chat window.

The most important prompt is the domain model.

A fully reviewed domain model is the strongest part of every code-generation
prompt that follows.

It tells AI:

These are the entities.
These are the valid states.
These are the invalid states.
These are the legal transitions.
These are the meaningful distinctions.
These are the expected failures.
These are the effect boundaries.
These are the things you may not change.

The model is the AI’s working understanding of the problem.

Not understanding in the human sense. But understanding in the engineering
sense.

The model is the software’s working understanding of the problem. It defines
the valid states, rules out the invalid ones, and gives every case a clear
meaning.

Without it, AI generates plausible code from an ambiguous request.

With it, AI generates inside a structure that humans have reviewed and the
compiler can help enforce.

## Why Functional Programming?

So where does Functional Programming fit in?

Functional Programming gives us the best tools for creating these models.

Not perfect tools. Not magic tools. But very good tools.

Functional Programming gives us:

algebraic data type
newtypes
immutability
pure functions
explicit effects
explicit errors
total functions
exhaustive pattern matching
domain-specific types
compiler-checked constraints

These tools let us move more of the system’s meaning out of comments, tests,
and programmer memory, and into the code itself.

Instead of this:

```purescript
type Payment =
  { status :: String
  , authorizationId :: Maybe String
  , captureId :: Maybe String
  , failureReason :: Maybe String
  }
```

We can model the domain like this:

```purescript
data PaymentState
  = Pending
  | Authorized AuthorizationId
  | Captured CaptureId
  | Failed FailureReason
```

Now a captured payment must have a CaptureId.

A failed payment must have a FailureReason.

A pending payment cannot accidentally have a capture id.

The invalid combinations are gone.

Not because we wrote more tests. Not because we wrote more comments. Not
because we trusted AI harder.

But because the model no longer allows them.

That is the value of Functional Programming in an AI world.

## The Compiler Becomes the First Reviewer

In most AI-assisted development, the compiler is treated like a syntax checker.

Does it compile? Great. Ship it.

But in Functional Programming, the compiler can become much more than that.

It can become the first code reviewer.

It can say:

You forgot a case.
That state does not exist.
That ID is the wrong kind of ID.
That function can fail and you did not handle the failure.
That effect cannot happen here.
That value may be missing and you did not deal with it.

This is a big deal since AI can generate code that looks right.

Bad AI code doesn’t always look bad. It often looks very reasonable.

But if the model is strong enough, the compiler can reject entire categories of
reasonable-looking nonsense.

A new FP pitch.

Not:

Functional Programming helps humans write better code.

But:

Functional Programming helps humans and compilers constrain AI-generated code.

That is a very different argument. And a much stronger one now.

## What About Tests?

At this point, someone will say:

Can’t we just use TypeScript and have AI write more tests?

Fair question.

And yes, we should absolutely use tests. AI-generated tests are useful.

But tests are not the same thing as a model.

Tests are examples. Types are boundaries.

A test says:

This case works.

A type says:

This invalid case cannot exist.

Those are not the same.

Also, if AI misunderstands the domain, it may generate tests that confirm the
misunderstanding.

Now you have code and tests that agree with each other. But they’re both wrong.

That’s not safety. That’s false confidence.

Tests are valuable after the model exists. They should verify behavior that
types cannot prove:

Business calculations
Integration behavior
Persistence round trips
Authorization rules
External API failures.
Concurrency problems.

But tests should not be our first line of defense against a weak model:

The rule should be:

Use types to prevent invalid programs. Use tests to verify meaningful behavior.

## The Triangle

The best AI-assisted workflow has three participants.

The human decides whether the model matches the real world.

AI proposes models, critiques designs, and generates implementation.

The compiler enforces as many rules as the model and type system can express.

Functional Programming strengthens the compiler’s corner of the triangle.

It gives the compiler more information.

More meaning. More constraints. More ways to say no.

And when AI is generating code, “no” is a very valuable word.

## The Model Must Be Immutable

Functional Programmers talk a lot about immutability.

Usually we mean runtime immutability, i.e. a value doesn’t change after it is
created. That prevents a whole class of bugs.

But in AI-assisted development, there is another kind of immutability.

Design immutability.

Once the domain model has been reviewed, AI should not casually change it.

Once the domain model has been reviewed, it becomes the approved understanding
of the problem.

AI may generate within the model. AI may not rewrite the model to make
implementation easier, compile or pass a test.

This distinction is critical.

Because AI will happily do things like:

add an optional field.
change an ID to a string.
add a status flag.
add a default case.
make aconstructor more “flexible”.

Those are not harmless implementation details. Those are changes to the meaning
of the system.

So the rule should be:

Model changes require review. Implementation changes must conform.

If AI believes the model is insufficient, it should stop.

Not push through. Not weaken the model. Not invent a workaround.

Stop. Propose a model change. Explain why it is necessary. Then let the human
review it.

Only then should implementation continue.

## The Workflow

So what does this look like in practice?

### 1. Human Describes the Domain

Start with meaning, not code.

Describe the business problem.

Describe the entities, the valid states, and the invalid ones.

Describe what must never happen.

Describe the external systems.

Describe the expected failures.

Describe the side effects.

But do not ask AI to build the feature yet.

Ask AI to model the problem:

Do not write implementation code yet.

First help me model this domain.

Identify the core entities, states, transitions, invariants, failures, 
and effects.

Prefer a functional model that makes invalid states unrepresentable.

### 2. AI Proposes a Model

AI creates a first draft.

That draft might include:

sum types
product types
newtypes
error types
state transitions
pure domain functions
validation boundaries
effect boundaries

At this stage, AI is not a programmer. It is a model proposer.

Its job is not to write the feature. Its job is to answer:

What are the legal shapes of this problem?

### 3. AI Critiques the Model

Now switch AI from proposer to critic.

Ask it to attack its own model:

Review this model harshly.

Find every place where invalid states are still representable.

Look for stringly typed fields, boolean state machines, optional fields 
hiding separate cases, nullable domain values, weak IDs, implicit transitions,
and effect leakage.

Do not generate implementation code.

Propose model improvements only.

This step matters. Because AI’s first model will often be too convenient.
Convenient for implementation.

Not necessarily correct for the domain.

### 4. Human Reviews the Model

This is the most important step.

The human’s job is to validate the model against the real world.

AI can propose. AI can critique. The compiler can enforce.

But the human decides whether the model represents the real world.

The human asks:

Is this actually how the domain works?
Are these states real?
Are these transitions legal?
Are these names correct?
Are any cases missing?
Are any cases impossible?
Is this too clever?
Is this too weak?
Will future programmers understand it?

This is where human judgment belongs. Not buried in a thousand-line diff.

Right here. At the model.

### 5. Freeze the Model

Once the model is approved, freeze it. Make it immutable.

The instruction to AI becomes:

The domain model is approved and frozen. (GIVE AI A REFERENCE TO THE MODEL)

Generate code that conforms to this model.

Do not modify the model.

If you believe the model is insufficient, stop and propose a model change 
separately with justification.

Do not proceed with implementation until the model change is reviewed.

This is the key shift:

The model becomes the strongest part of every prompt that follows.

### 6. AI Generates Inside the Model

Now AI can write code. Now generation makes sense.

Because now AI isn’t making up the domain model as it goes. It is implementing
within a reviewed structure.

It can write constructors, validators, transition functions, encoders,
decoders, parsers, API handlers, database mappings, tests, UI adapters,
boilerplate, etc.

But it must not change the model.

The model defines the invariants AI must preserve while generating the
implementation.

In other words, it defines the states, transitions, and distinctions the code
is not allowed to violate.

### 7. AI Explains How the Code Preserves the Model

Before accepting the implementation, ask AI to justify it.

Explain how this implementation preserves the domain model’s invariants.

List each invariant and where the code enforces it.

Identify anything the compiler cannot enforce and that must be tested.

Now AI is not merely producing code. It is explaining the relationship between
code and model.

That is the relationship we care about.

### 8. Generate Tests

Now generate tests.

Not before the model. After the model.

The tests should cover behavior the type system cannot fully prove:

business rules
calculations
edge cases
integration behavior
external failures
authorization
persistence
regressions

Tests are still necessary. They are just no longer carrying the whole burden.

### 9. Human Reviews Conformance

The human review is now much more focused.

Instead of asking: Is this generated code right?

The human asks: Does this generated code conform to the approved model?

That is a much better question. And a much better review.

### 10. Reopen the Model When Necessary

Sometimes implementation reveals a gap. That’s fine.

The model may be wrong. The model may be incomplete.

But the process should be explicit:

Stop implementation.
Propose a model change.
Review the model.
Freeze the new model.
Resume implementation.

Do not let the model drift casually.

Do not let every prompt invent a new local understanding of the system.

That’s how the design starts to drift.

## The Real Value Proposition

So why Functional Programming in an AI world?

Because AI makes code cheap. But cheap code is not the goal.

Correct code is the goal.

Maintainable code is the goal.

Code built on the right model is the goal.

Functional Programming gives us the best tools for creating a reviewed,
immutable domain model that constrains every line of AI-generated code that
follows.

It lets us turn vague intent into explicit structure.

It lets us make impossible states impossible.

It lets us move more errors from runtime to compile time.

It lets us separate pure domain logic from messy effects.

It lets us give the compiler enough information to keep AI honest.

AI generates. Humans judge. FP models and constrains. The compiler enforces.

That is the new triangle.

And that is why Functional Programming still matters.

Maybe more than ever.

P.S. My book is Functional Programming Made Easier: A Step-by-Step Guide.
