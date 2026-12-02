using Pigeons

result = pigeons(
    target = toy_mvn_target(10),
    n_chains = 4,
    n_rounds = 3,
    checked_round = 3,
    checkpoint = true,
    on = MPIProcesses(
        n_mpi_processes = 2,
        n_threads = 1,
        memory = "3G",
        walltime = "00:10:00",
        add_to_submission = [
            "#SBATCH --nodes=2",
            "#SBATCH --ntasks-per-node=1"]))

println("Submitted: ", result.exec_folder)
println("Use `watch(result)` to inspect progress and `Pigeons.load(result)` after completion.")
