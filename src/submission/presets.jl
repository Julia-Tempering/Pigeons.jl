#=
Presets for various clusters. 

Pull requests to include other systems 
are welcome. 
=#



""" 
$SIGNATURES

Compute Canada clusters. 
"""
setup_mpi_compute_canada() = 
    setup_mpi(
        submission_system = :slurm,
        environment_modules = ["julia/1.11.3"],
        library_name = find_libmpi_from_mpiexec()
    )


"""
$TYPEDSIGNATURES

Configure Pigeons for a Slurm cluster created by AWS ParallelCluster.

AWS ParallelCluster places an EFA-enabled Open MPI installation on `PATH`, so
no environment module is required. The optional `partition` should match the
name of the ParallelCluster Slurm queue. Additional scheduler directives can be
provided with `add_to_submission`.
Use `library_name` to override automatic discovery of the Open MPI library.
"""
setup_mpi_aws_parallelcluster(; args...) = setup_mpi(_aws_parallelcluster_mpi_settings(; args...))

function _aws_parallelcluster_mpi_settings(;
        partition::Union{Nothing, String} = nothing,
        add_to_submission::Vector{String} = String[],
        library_name::Union{Nothing, String} = find_libmpi_from_mpiexec())
    partition_directive = isnothing(partition) ? String[] : ["#SBATCH --partition=$partition"]
    MPISettings(
        submission_system = :slurm,
        add_to_submission = [partition_directive; add_to_submission],
        environment_modules = String[],
        library_name = library_name)
end


"""
$SIGNATURES 

UBC Sockeye cluster. 
"""
setup_mpi_sockeye(my_user_allocation_code) =
    setup_mpi(
        submission_system = :slurm,
        environment_modules = [],
        add_to_submission = [
            "#SBATCH -A $my_user_allocation_code"
            "#SBATCH --nodes=1-10000"  # required by cluster
        ], 
        library_name = "/arc/project/st-alexbou-1/software/openmpi/lib/libmpi", # Note: this will get moved to a dedicated module (WIP)
        mpiexec = """/arc/project/st-alexbou-1/software/openmpi/bin/mpiexec --output-filename "\$MPI_OUTPUT_PATH/mpi_out" --merge-stderr-to-stdout"""
    )



""" 
$SIGNATURES

Harvard Canon clusters. 
"""
setup_mpi_harvard_canon() = 
    setup_mpi(
        submission_system = :slurm,
        environment_modules = ["intel", "intelmpi"],
        mpiexec = """srun -n "\$SLURM_NTASKS\" --mpi=pmi2"""
    )
