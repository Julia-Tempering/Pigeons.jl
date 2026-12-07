include("supporting/turing_models.jl")
include("supporting/mpi_test_utils.jl")

using BenchmarkTools

n_mpis = set_n_mpis_to_one_on_windows(2)
record = [swap_acceptance_pr, index_process, log_sum_ratio, round_trip, energy_ac1]
targets = Any[toy_mvn_target(1)]
is_windows_in_CI() || push!(targets, toy_stan_target(1))
results = String[] # stores exec folders for afterwards testing `compare_checkpoints`

explorer = AutoMALA()
multithreaded = false

target = toy_stan_target(1; make_args = Vector{String}())
time1 = @belapsed r = pigeons(;
    target,
    n_rounds = 10,
    n_chains = 4,
    explorer,
    checked_round = 3,
    multithreaded,
    record,
    checkpoint = true,
    on = ChildProcess(
            n_local_mpi_processes = n_mpis,
            n_threads = multithreaded ? 2 : 1,
            mpiexec_args = extra_mpi_args(),
            dependencies = [BridgeStan]
            ))

target = toy_stan_target(1; make_args = ["STAN_THREADS=true"])
time2 = @belapsed r = pigeons(;
    target,
    n_rounds = 10,
    n_chains = 4,
    explorer,
    checked_round = 3,
    multithreaded,
    record,
    checkpoint = true,
    on = ChildProcess(
            n_local_mpi_processes = n_mpis,
            n_threads = multithreaded ? 2 : 1,
            mpiexec_args = extra_mpi_args(),
            dependencies = [BridgeStan]
            ))

target = toy_stan_target(1; make_args = ["STAN_THREADS=true","TBB_LIBRARIES=tbb"])
time3 = @belapsed r = pigeons(;
    target,
    n_rounds = 10,
    n_chains = 4,
    explorer,
    checked_round = 3,
    multithreaded,
    record,
    checkpoint = true,
    on = ChildProcess(
            n_local_mpi_processes = n_mpis,
            n_threads = multithreaded ? 2 : 1,
            mpiexec_args = extra_mpi_args(),
            dependencies = [BridgeStan]
            ))


multithreaded = true
target = toy_stan_target(1; make_args = ["STAN_THREADS=true"])
time4 = @belapsed r = pigeons(;
    target,
    n_rounds = 10,
    n_chains = 4,
    explorer,
    checked_round = 3,
    multithreaded,
    record,
    checkpoint = true,
    on = ChildProcess(
            n_local_mpi_processes = n_mpis,
            n_threads = multithreaded ? 2 : 1,
            mpiexec_args = extra_mpi_args(),
            dependencies = [BridgeStan]
            ))


@show time1, time2, time3, time4