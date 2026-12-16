# Documentation generation

## To generate the documentation locally

From the root of the Pigeons repo:

```julia-repl
$ julia --project=docs
julia> import Pkg; Pkg.instantiate()

julia> include("docs/make.jl")
```

### To preview the generated documentation

From the same Julia session, serve the built site with VitePress and open the
local URL it prints. This uses the Node.js runtime installed by DocumenterVitepress.

```julia
using DocumenterVitepress: node
run(`$(node()) docs/node_modules/vitepress/bin/vitepress.js preview docs/build/.documenter`)
```

If the documentation build hangs (https://github.com/Julia-Tempering/Pigeons.jl/issues/60)
a workaround is the following:

1. start a REPL in VSCode
2. run the documentation from there

## Generating a single page

See `docs/toggle.jl`.
