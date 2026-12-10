# Purpose: To reproduce the plot in figure 2 of paper "Optimal slice-adaptive tuning of hybrid slice sampling": https://arxiv.org/pdf/2609.08172

# loading required packages
using Pigeons, Plots
import Pigeons: Replica, slice_coord!, create_recorders
using OnlineStatsBase: value

# uniform pdf
logp(s) = (0 ≤ s[1] ≤ 1) ? 0.0 : -Inf

# all the recorders
const PHASES = (:explorer_n_logprobs_doubling, :explorer_n_logprobs_shrink,
                :explorer_n_logprobs_accept, :explorer_n_logprobs)

# mean evaluations per iteration at fixed w, for each recorder in PHASES
function lazy_costs(w; T = 10^6, seed = 1)
    h = LazySliceSampler(w = w)
    recs = create_recorders([getfield(Pigeons, p) for p in PHASES])
    state = [0.5]
    replica = Replica(state, 1, Pigeons.SplittableRandom(seed), recs, 1)
    pointer = Ref(state, 1)
    for _ in 1:T
        state[1] = rand(replica.rng)                       
        slice_coord!(h, replica, pointer, logp, 0.0, (1, 1), Float64)  
    end
    n_evals(p) = (d = value(recs[p]); haskey(d, 1) ? value(d[1]) : 0.0)
    c = map(n_evals, PHASES)
    c[1] + c[2] + c[3] == c[4] || error("phase counts don't sum to total at w = $w")
    return c ./ T
end

# setting same w as in paper and calling lazy_costs
ws = 10.0 .^ (-3:0.05:3)                                 
res = [lazy_costs(w) for w in ws]
M = [r[j] for r in res, j in 1:4]

# Closed-form costs from cost_formulae.jl in Trevor's `lazy-slice-sampling` github repo
step_slice_cost(w,λ) = 2 + λ/w
step_accept_cost(w,λ) = 0
step_shrink_cost(w,λ) = 2.0*(λ/w+1)*log(1+w/λ) - 1.0
function double_slice_cost(w, λ)
    n0 = max(0, ceil(log2(λ/w))); c0 = λ/(w*2^n0)
    2 + n0 + 2c0
end
function double_accept_cost(w, λ)
    n0 = max(0, ceil(log2(λ/w))); c0 = λ/(w*2^n0)
    c0/3 + max(0, c0/3 + n0 - 1 - (1 - 2.0^(1-n0))/c0 + (1 - 4.0^(1-n0))/(9c0^2))
end
function double_shrink_cost(w, λ)
    n0 = max(0, ceil(log2(λ/w))); c0 = λ/(w*2^n0)
    1 + 2*(log(2)*c0 - (1+c0)*log(c0) - 1 + 0.5*sum((1 + c0/2^j)*log(1 + c0/2^j) for j in 0:50))
end
step_cost_total(w)   = step_slice_cost(w, 1) + step_shrink_cost(w, 1)
double_cost_total(w) = double_slice_cost(w, 1) + double_accept_cost(w, 1) + double_shrink_cost(w, 1)

# Pigeons Monte Carlo (lazy cached doubling), on the same grid ws
lazy_slice, lazy_shrink, lazy_accept = M[:, 1], M[:, 2], M[:, 3]
lazy_total = lazy_slice .+ lazy_shrink .+ lazy_accept

default(titlefontsize = 18, guidefontsize = 16, tickfontsize = 14, legendfontsize = 14,
        linewidth = 2, label = nothing, xscale = :log10, yscale = :identity,
        xlabel = "w/λ", ylabel = "Expected Cost", dpi = 200, color = :black)


# Figure 2(b): doubling — black = cached (analytic), grey = lazy (Pigeons MC)
p = plot(ws, double_slice_cost.(ws, 1.0), linestyle = :dot)
plot!([NaN], [NaN], linewidth = 1, linestyle = :dot, label = "Slice")
plot!(ws, lazy_slice, color = :grey, linestyle = :dot)
plot!(ws, double_shrink_cost.(ws, 1.0), linestyle = :dash)
plot!([NaN], [NaN], linewidth = 1, linestyle = :dash, label = "Shrink")
plot!(ws, double_accept_cost.(ws, 1.0), linestyle = :dashdot)
plot!([NaN], [NaN], linewidth = 1, linestyle = :dashdot, label = "Accept")
plot!(ws, lazy_accept, color = :grey, linestyle = :dashdot)
plot!(ws, double_cost_total.(ws), linestyle = :solid)
plot!([NaN], [NaN], linewidth = 1, linestyle = :solid, label = "Total")
plot!(ws, lazy_total, color = :grey, linestyle = :solid)
savefig(p, joinpath(@__DIR__, "doubling_costs.png"))
