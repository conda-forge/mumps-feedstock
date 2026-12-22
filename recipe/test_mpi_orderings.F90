! Solve a 3D Laplacian under mpiexec with each ordering the Windows build ships,
! and check that MUMPS really used the requested one (it falls back to another
! ordering with only a warning when one is missing).
!
! The problem is large enough to go through the nested-dissection code. The
! bundled 5x5 examples never reach SCOTCH_graphOrder* / SCOTCH_dgraphOrder*,
! where win-64 scotch builds with a bad context.c patch corrupted the heap
! (0xc0000374).
program test_mpi_orderings
  implicit none
  include 'mpif.h'
  include 'dmumps_struc.h'
  integer, parameter :: m = 20, n = m*m*m
  integer :: ierr, rank, rep

  call mpi_init(ierr)
  call mpi_comm_rank(MPI_COMM_WORLD, rank, ierr)

  ! repeated, because heap corruption may only show up in a later allocation
  do rep = 1, 3
    call solve('PORD     ', 1, 4, 0, 4)
    call solve('METIS    ', 1, 5, 0, 5)
    call solve('SCOTCH   ', 1, 3, 0, 3)
    call solve('PT-SCOTCH', 2, 7, 1, 1)
  end do

  if (rank == 0) print '(A)', 'OK: all orderings'
  call mpi_finalize(ierr)

contains

  ! analysis: ICNTL(28), 1 = sequential, 2 = parallel
  ! seq_ord:  ICNTL(7);  par_ord: ICNTL(29)
  ! expected: INFOG(7), the ordering actually used
  subroutine solve(name, analysis, seq_ord, par_ord, expected)
    character(*), intent(in) :: name
    integer, intent(in) :: analysis, seq_ord, par_ord, expected
    type(dmumps_struc) :: id
    integer :: nprocs, nz, i, j, k, row, bad
    double precision :: err

    call mpi_comm_size(MPI_COMM_WORLD, nprocs, ierr)
    id%comm = MPI_COMM_WORLD
    id%par = 1
    id%sym = 0
    id%job = -1
    call dmumps(id)
    id%icntl(1:4) = (/6, 0, 0, 1/)
    id%icntl(7) = seq_ord
    id%icntl(18) = 3
    id%icntl(28) = analysis
    id%icntl(29) = par_ord
    id%n = n

    ! distributed input: rows dealt round-robin over the ranks
    allocate (id%irn_loc(7*(n/nprocs + 1)), id%jcn_loc(7*(n/nprocs + 1)), &
              id%a_loc(7*(n/nprocs + 1)))
    if (rank == 0) then
      allocate (id%rhs(n))
      id%rhs = 0d0
    end if
    nz = 0
    do k = 1, m
      do j = 1, m
        do i = 1, m
          row = i + m*(j - 1) + m*m*(k - 1)
          ! right-hand side for the solution x = 1: the row sum
          if (rank == 0) id%rhs(row) = 6d0 - count((/i > 1, i < m, j > 1, j < m, k > 1, k < m/))
          if (mod(row, nprocs) /= rank) cycle
          call add(id, nz, row, row, 6d0)
          if (i > 1) call add(id, nz, row, row - 1, -1d0)
          if (i < m) call add(id, nz, row, row + 1, -1d0)
          if (j > 1) call add(id, nz, row, row - m, -1d0)
          if (j < m) call add(id, nz, row, row + m, -1d0)
          if (k > 1) call add(id, nz, row, row - m*m, -1d0)
          if (k < m) call add(id, nz, row, row + m*m, -1d0)
        end do
      end do
    end do
    id%nnz_loc = nz

    id%job = 6
    call dmumps(id)

    bad = 0
    if (rank == 0) then
      err = huge(err)
      if (id%infog(1) == 0) err = maxval(abs(id%rhs - 1d0))
      print '(A,A,4(A,I0),A,ES9.2)', name, ':', ' INFOG(1)=', id%infog(1), &
        ' ordering=', id%infog(7), ' analysis=', id%infog(32), &
        ' factor entries=', id%infog(29), ' max error=', err
      if (id%infog(1) /= 0 .or. id%infog(7) /= expected .or. &
          id%infog(32) /= analysis .or. err > 1d-8) bad = 1
    end if
    call mpi_bcast(bad, 1, MPI_INTEGER, 0, MPI_COMM_WORLD, ierr)
    if (bad /= 0) then
      if (rank == 0) print '(A,A)', 'FAIL: ', name
      call mpi_abort(MPI_COMM_WORLD, 1, ierr)
    end if

    deallocate (id%irn_loc, id%jcn_loc, id%a_loc)
    if (rank == 0) deallocate (id%rhs)
    id%job = -2
    call dmumps(id)
  end subroutine solve

  subroutine add(id, nz, row, col, val)
    type(dmumps_struc), intent(inout) :: id
    integer, intent(inout) :: nz
    integer, intent(in) :: row, col
    double precision, intent(in) :: val
    nz = nz + 1
    id%irn_loc(nz) = row
    id%jcn_loc(nz) = col
    id%a_loc(nz) = val
  end subroutine add

end program test_mpi_orderings
