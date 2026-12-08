# ADR-0001: IR first, raw preserved
Status: accepted. Every object is lowered to a declarative IR that is the only contract between
stages. Normalised fields never replace the original (`raw_sql`, `ExprText.raw`, `extra`), AST
slots are optional, and readers refuse a different `ir_version`. Consequence: new targets (PG,
low-code) read the same files, and an unsupported construct is visible instead of being lost.
