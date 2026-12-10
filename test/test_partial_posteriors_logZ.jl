using Pigeons
using Distributions
using LinearAlgebra
using Random
using Plots
import Pigeons: _stepping_stone_per_chain 


# PartialPosteriorLogPotential struct is defined so that I can compute
# log p(θ) + ∑_{i=1}^n log_likelihood(D_i | θ)
# if n = 0, I simply get (normalized) prior.

struct PartialPosteriorLogPotential{P, L}
    log_prior::P            # θ -> log p (θ)
    log_lik_each::Vector{L} # log_lik_each[i](θ) = log p(D_i | θ)
    n::Int
    dim::Int
end

(lp::PartialPosteriorLogPotential)(θ) = lp.log_prior(θ) + sum(lp.log_lik_each[i](θ) for i in 1:lp.n; init=0.0)

Pigeons.initialization(lp::PartialPosteriorLogPotential, rng::AbstractRNG, _) = randn(rng, lp.dim)


# A function where user specify prior for their model along with log_likelihood function for each data point
# Another thing user has to specify is n_grid, e.g., [0, n_1, n_2, ..., N] which means how many data points to consider for each distribution in the path
# Lastly, user needs to specify dimension of the problem. 
function build_partial_posterior_path(log_prior, log_lik_each, n_grid, dim)
    @assert n_grid[1] == 0 && issorted(n_grid)    # we need first distribution in the path to be prior, thus first element in n_grid must be 0. Also, n_grid must be sorted 
    knots = [PartialPosteriorLogPotential(log_prior, log_lik_each, n, dim) for n in n_grid]
    return Pigeons.MultiStepsInterpolatingPath(knots)
end


# Creating a wrapper for NonReversiblePT which turnsoff schedule adaptation
# The only override here is on adapt_tempering, forcing to keep the initial uniform schedule (chains exactly at knot positions) for every round.
# Everything else is handled by inner Pigeons.NonReversiblePT.

struct FixedScheduleNRPT 
    inner::Pigeons.NonReversiblePT
end

# blocking adapt_tempering
Pigeons.adapt_tempering(t::FixedScheduleNRPT, args...) = t

# rest everything is handled by Pigeons.NonReversiblePT
Pigeons.find_log_potential(replica, t::FixedScheduleNRPT, shared) = Pigeons.find_log_potential(replica, t.inner, shared)
Pigeons.n_chains(t::FixedScheduleNRPT) = Pigeons.n_chains(t.inner)
Pigeons.global_barrier(t::FixedScheduleNRPT) = Pigeons.global_barrier(t.inner)
Pigeons.tempering_recorder_builders(t::FixedScheduleNRPT) = Pigeons.tempering_recorder_builders(t.inner)
Pigeons.create_pair_swapper(t::FixedScheduleNRPT, target) = Pigeons.create_pair_swapper(t.inner, target)
_stepping_stone_per_chain(pt::Pigeons.PT, t::FixedScheduleNRPT) =
    _stepping_stone_per_chain(pt, t.inner)


# create tempering override - when the target is a MultiStepsInterpolatingPath, we build a NonReversiblePT
# with an explicit equally-spaced schedule (chains land exactly on knots).
# Then wrap it in in FixedScheduleNRPT so adaptation is disabled.
function Pigeons.create_tempering(inputs::Pigeons.Inputs)
    if inputs.target isa Pigeons.MultiStepsInterpolatingPath
        schedule = Pigeons.equally_spaced_schedule(Pigeons.n_chains(inputs))
        return FixedScheduleNRPT(
            Pigeons.NonReversiblePT(inputs.target, schedule, nothing))
    elseif (Pigeons.n_chains_fixed(inputs) == 0) ||
           (Pigeons.n_chains_var(inputs)   == 0)
        return Pigeons.NonReversiblePT(inputs)
    else
        return Pigeons.StabilizedPT(inputs)
    end
end

function Base.getproperty(t::FixedScheduleNRPT, name::Symbol)
    name === :inner && return getfield(t, :inner)
    return getproperty(getfield(t, :inner), name)
end

function Pigeons._stepping_stone_per_chain(pt::Pigeons.PT, t::FixedScheduleNRPT)
    return Pigeons._stepping_stone_per_chain(pt, t.inner)
end



################## Examples #######################

# Polynomial regression target
# Model:  Y_i = ∑_{j=0}^d β_j x_i^j + ϵ_i, ϵ_i ∼ N(0, σ_obs^2)
# Prior: β ∼ N(0, τ^2 I_{d + 1})
# Returns a MultiStepsInterpolatingPath ready to pass to Pigeons()

function poly_partial_posterior_path(x, y, σ_obs, τ, d, n_grid)
    ϕ(x_i) = [x_i^j for j in 0:d]
    log_prior = nothing

    # setting specific prior based on the degree of the model
    if d == 2
        log_prior = θ -> logpdf(MvNormal([0.75, -1.2, 0.9], 1 * I(3)), θ)
    elseif d == 7
        log_prior = θ -> logpdf(MvNormal([0.75, -1.2, 0.9, 0.8, 0.1, -0.1, 0.2, -0.2], I(8)), θ)
    else
        log_prior = θ -> logpdf(MvNormal(zeros(d + 1), 1 * I(d+1)), θ)
    end
    log_lik_each = [θ -> logpdf(Normal(dot(θ, ϕ(x[i])), σ_obs), y[i]) for i in eachindex(x)]
    return build_partial_posterior_path(log_prior, log_lik_each, n_grid, d+1)
end

# Generating data from a true model and then comparing log Z curves of different models over partial posteriors.
seed     = 1
N        = 500
d_true   = 3                                    # true generating polynomial degree
degrees  = [2, 3, 7]                                  # candidate model degrees
σ_obs    = 0.5
τ        = 3.0
n_grid   = 0:500
n_rounds = 8                                   # Pigeons default

Random.seed!(seed)
β_true = [0.8, -1.0, 1.0, 1.0]
@assert length(β_true) == d_true + 1            
x = rand(Uniform(-1, 1), N)
y = [sum(β_true[j+1] * xi^j for j in 0:d_true) + σ_obs * randn() for xi in x]

logZ_by_degree = Dict{Int, Vector{Float64}}()
logZse_by_degree = Dict{Int, Vector{Float64}}()
for d in degrees
    target = poly_partial_posterior_path(x, y, σ_obs, τ, d, n_grid)
    pt = pigeons(
        target   = target,
        n_chains = length(n_grid),
        n_rounds = n_rounds,
        record   = [Pigeons.log_sum_ratio, Pigeons.log_sum_ratio_sq, Pigeons.online],
        seed = seed
    )
    res = stepping_stone_per_chain(pt)
    @show res.se
    @show extrema(res.se)
    logZ_by_degree[d] = res.log_norm_constants
    logZse_by_degree[d] = res.se
    println("degree $d done: log Z_N = ", round(last(res.log_norm_constants), digits=3))
end

plt1 = plot(xlabel = "n", ylabel = "log Z_n",
            title  = "log Z curves over partial posteriors",
            legend = :outertopright)
for d in sort(collect(keys(logZ_by_degree)))
    marker = (d == d_true) ? :star5 : :circle
    plot!(plt1, n_grid, logZ_by_degree[d];
          ribbon    = 1.96 .* logZse_by_degree[d],
          fillalpha = 0.5,
          label     = "degree $d" * (d == d_true ? " (true)" : ""),
 linewidth = 1)
end
display(plt1)


######################################

# # Generating data from Weibull target
# seed = 1
# N = 50
# k = 1.5
# λ = 1
# n_grid = 0:50
# n_rounds = 10

# Random.seed!(seed)
# truth = Weibull(k, λ)
# y = rand(truth, N)

# """
# Two candidate models I am considering are Log-Normal(mu, sig) and Weibull(k, λ)
# """

# function weibull_loglik(logk, logλ, logy)
#     k = exp(logk)
#     z = k * (logy - logλ)
#     return logk - logλ + (k - 1) * (logy - logλ) - exp(z)
# end

# # LogNormal log-density at y, parameterized by (μ, logσ):
# function lognormal_loglik(μ, logσ, logy)
#     σ = exp(logσ)
#     return -logy - logσ - 0.5 * log(2π) - 0.5 * ((logy - μ) / σ)^2
# end

# function weibull_partial_posterior_path(y, n_grid)
#     logy = log.(y)
#     log_prior = θ -> logpdf(MvNormal([0, 0], I(2)), θ)
#     log_lik_each = [θ -> weibull_loglik(θ[1], θ[2], logy[i]) for i in eachindex(y)]
#     return build_partial_posterior_path(log_prior, log_lik_each, n_grid, 2)
# end

# function lognormal_partial_posterior_path(y, n_grid)
#     logy = log.(y)
#     log_prior = θ -> logpdf(Normal(-0.23, 0.5), θ[1]) + logpdf(Normal(0.157, 0.5), θ[2])
#     log_lik_each = [θ -> lognormal_loglik(θ[1], θ[2], logy[i]) for i in eachindex(y)]
#     return build_partial_posterior_path(log_prior, log_lik_each, n_grid, 2)
# end


# # getting logZ curve for logNormal model
# lognormal_logZ = Vector{Float64}
# lognormal_logZ_se = Vector{Float64}
# weibull_logZ = Vector{Float64}
# weibull_logZ_se = Vector{Float64}

# lognormal_pt = pigeons(
#     target = lognormal_partial_posterior_path(y, n_grid),
#     n_chains = length(n_grid),
#     n_rounds = n_rounds,
#     record   = [Pigeons.log_sum_ratio, Pigeons.log_sum_ratio_sq, Pigeons.online],
#     seed = seed
# )
# lognormal_res = stepping_stone_per_chain(lognormal_pt)
# lognormal_logZ = lognormal_res.log_norm_constants
# lognormal_logZ_se = lognormal_res.se

# weibull_pt = pigeons(
#     target = weibull_partial_posterior_path(y, n_grid),
#     n_chains = length(n_grid),
#     n_rounds = n_rounds,
#     record   = [Pigeons.log_sum_ratio, Pigeons.log_sum_ratio_sq, Pigeons.online],
#     seed = seed
# )
# weibull_res = stepping_stone_per_chain(weibull_pt)
# weibull_logZ = weibull_res.log_norm_constants
# weibull_logZ_se = weibull_res.se


# plt1 = plot(xlabel = "n", ylabel = "log Z_n",
# title = "log Z curves over partial posteriors",
# legend = :outertopright)

# plot!(plt1, n_grid, lognormal_logZ;
# ribbon = 1.96 .* lognormal_logZ_se,
# fillalpha = 0.5,
# label = "Log-Normal model",
# linewidth = 1)

# plot!(plt1, n_grid, weibull_logZ;
# ribbon = 1.96 .* weibull_logZ_se,
# fillalpha = 0.5,
# label = "Weibull model",
# linewidth = 1)

# display(plt1)


#########################################
# Generating data from AR(3) process
# seed = 1
# N = 150
# p_true = 2
# ϕ_true = [0.5, 0.2]
# σ_obs = 0.5
# orders = [2, 3]
# p_max = maximum(orders)
# n_grid = 0:(N - p_max)
# n_rounds = 10

# Random.seed!(seed)
# c_true = 1.0
# burnin = 500
# yf = zeros(N + burnin)
# for t in (p_true+1):(N+burnin)
#     yf[t] = c_true + sum(ϕ_true[j] * yf[t-j] for j in 1:p_true) + σ_obs * randn()
# end
# y = yf[burnin+1:end]

# # function that returns a MultiStepsInterpolatingPath
# function ar_partial_posterior_path(y, p, n_grid)
#     ϕ(t) = vcat(1.0, [y[t-j] for j in 1:p])
#     log_prior = nothing
#     if p == 1
#         log_prior = θ -> logpdf(MvNormal([0.8, 0.4], 1 * I(2)), θ)
#     elseif p == 5
#         log_prior = θ -> logpdf(MvNormal([0.8, 0.4, 0.3, 0.1, 0.1, 0.1], I(4)), θ)
#     else
#         log_prior = θ -> logpdf(MvNormal(zeros(p + 1), 1 * I(p+1)), θ)
#     end

#     resp_times = (p_max + 1):length(y)
#     log_lik_each = [θ -> logpdf(Normal(dot(θ, ϕ(t)), σ_obs), y[t]) for t in resp_times]
#     return build_partial_posterior_path(log_prior, log_lik_each, n_grid, p+1)
# end

# logZ_by_order = Dict{Int, Vector{Float64}}()
# logZse_by_order = Dict{Int, Vector{Float64}}()
# for p in orders
#     target = ar_partial_posterior_path(y, p, n_grid)
#     pt = pigeons(
#         target   = target,
#         n_chains = length(n_grid),
#         n_rounds = n_rounds,
#         record   = [Pigeons.log_sum_ratio, Pigeons.log_sum_ratio_sq, Pigeons.online], multithreaded = true,
#         seed = seed
#     )
#     res = stepping_stone_per_chain(pt)
#     @show res.se
#     @show extrema(res.se)
#     logZ_by_order[p] = res.log_norm_constants
#     logZse_by_order[p] = res.se
#     println("order $p done: log Z_N = ", round(last(res.log_norm_constants), digits=3))
# end

# plt1 = plot(xlabel = "n", ylabel = "log Z_n",
#             title  = "log Z curves over partial posteriors",
#             legend = :outertopright)
# for p in sort(collect(keys(logZ_by_order)))
#     marker = (p == p_true) ? :star5 : :circle
#     plot!(plt1, n_grid, logZ_by_order[p];
#           ribbon    = 1.96 .* logZse_by_order[p],
#           fillalpha = 0.5,
#           label     = "order $p" * (p == p_true ? " (true)" : ""),
#           linewidth = 1)
# end
# display(plt1)

