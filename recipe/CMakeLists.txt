###############################################################################
#    Try to compile MUMPS.
#
#   Record of revision:
#      Date        Programmer           Description of change
#    =========     ==========           =====================
#    Nov 2016        YUAN Xi                 Original
#    Nov 2017     Richard Otis         -DAdd_ for m2w64 support
#    Oct 2018     Joseph Weston     Enable builds for all supported precisions
#    Oct 2018     Joseph Weston     Modify for use with MUMPS 5.1.x
###############################################################################

cmake_minimum_required(VERSION 3.14.0)


###############################################################################
# Project name
###############################################################################
project(MUMPS Fortran C)

###############################################################################
# Options
###############################################################################


find_package(BLAS)
if(NOT BLAS_FOUND)
  message(FATAL_ERROR "BLAS not found")
endif()

find_package(LAPACK)
if(NOT LAPACK_FOUND)
  message(FATAL_ERROR "LAPACK not found")
endif()

# -DWITH_MPI
option(WITH_MPI "for parallel environment with MPI" OFF)
if(WITH_MPI AND WIN32)
  # Windows: Intel MPI (conda impi-devel) + MKL ScaLAPACK/BLACS, wired up by
  # hand: FindMPI needs MPI_CXX here (not a project language) and does not know
  # the conda layout.
  #
  # impi.dll exports the Fortran MPI procedures in every spelling
  # (mpi_send, mpi_send_, MPI_SEND) but the mpif.h COMMON blocks (MPI_IN_PLACE,
  # MPI_BOTTOM, ...) only in upper case (MPIPRIV1, ...). With
  # /names:lowercase /assume:underscore ifx references __imp_mpipriv1_, so we
  # compile against a copy of mpif.h that aliases each COMMON block to its
  # exported name. MUMPS uses MPI_IN_PLACE heavily.
  if(NOT MPI_ROOT)
    set(MPI_ROOT "$ENV{I_MPI_ROOT}")
  endif()
  if(NOT EXISTS "${MPI_ROOT}/include/mpif.h")
    message(FATAL_ERROR "Intel MPI not found (MPI_ROOT=${MPI_ROOT})")
  endif()
  set(MPI_ALIAS_INCLUDE "${CMAKE_BINARY_DIR}/mpi_alias_include")
  file(READ "${MPI_ROOT}/include/mpif.h" _mpif)
  set(_alias "")
  foreach(_blk MPIFCMB5 MPIFCMB9 MPIFCMBa MPIPRIV1 MPIPRIV2 MPIPRIVC)
    string(FIND "${_mpif}" "/${_blk}/" _pos)
    if(NOT _pos EQUAL -1)
      string(TOUPPER "${_blk}" _up)
      string(APPEND _alias "!DEC$ ATTRIBUTES ALIAS:'${_up}' :: /${_blk}/\n")
    endif()
  endforeach()
  file(WRITE "${MPI_ALIAS_INCLUDE}/mpif.h" "${_mpif}\n${_alias}")
  message(STATUS "Intel MPI: ${MPI_ROOT}; mpif.h COMMON aliases:\n${_alias}")
  include_directories(BEFORE "${MPI_ALIAS_INCLUDE}")
  include_directories("${MPI_ROOT}/include")
  set(MPI_WIN_LIBRARIES "${MPI_ROOT}/lib/impi.lib")
  # MPI_ROOT is the conda Library prefix: MKL, SCOTCH and METIS live there too
  link_directories("${MPI_ROOT}/lib")
  set(SCALAPACK_LIBRARIES mkl_scalapack_lp64_dll mkl_blacs_lp64_dll)
  # Same orderings as Makefile.conda.PAR except ParMETIS, which has no win-64
  # package. ptesmumps replaces esmumps. Do not build against a win-64 libscotch
  # older than 7.0.18: most of those corrupt the heap in SCOTCH_graphOrder*
  # (wrong offsets in scotch-feedstock's 0004-win-fix-context.c.patch).
  set(MUMPS_ORDERINGS -Dpord -Dmetis -Dscotch -Dptscotch)
  set(ORDERING_LIBRARIES ptesmumps ptscotch ptscotcherr scotch metis)
  message(STATUS "MUMPS orderings: ${MUMPS_ORDERINGS}")
elseif(WITH_MPI)
  find_package(MPI REQUIRED)
  if(MPI_Fortran_FOUND AND MPI_CXX_FOUND AND MPI_C_FOUND)
    include_directories(${MPI_C_INCLUDE_PATH})
    set(CMAKE_C_LINK_FLAGS ${CMAKE_C_LINK_FLAGS} ${MPI_C_LINK_FLAGS})
    set(CMAKE_CXX_LINK_FLAGS ${CMAKE_CXX_LINK_FLAGS} ${MPI_CXX_LINK_FLAGS})
    set(CMAKE_Fortran_LINK_FLAGS ${CMAKE_Fortran_LINK_FLAGS} ${MPI_Fortran_LINK_FLAGS})
  else()
    set(WITH_MPI OFF)
  endif()
endif()

# Intel Fortran (ifx) on Windows: force lowercase+underscore naming to match
# the -DAdd_ convention, and enable debug symbols.
if(CMAKE_Fortran_COMPILER_ID STREQUAL "IntelLLVM" AND WIN32)
  set(CMAKE_Fortran_FLAGS "${CMAKE_Fortran_FLAGS} /names:lowercase /assume:underscore")
  # Match the dynamic CRT (/MD) used by the C objects; otherwise ifx defaults to
  # /libs:static and drags in libucrt.lib, which lacks __imp_* entries for
  # remove/strdup/_ftime64/ferror/fread/fseek and fails to link the DLLs.
  set(CMAKE_Fortran_FLAGS "${CMAKE_Fortran_FLAGS} /libs:dll /threads")
endif()

include_directories(
  ${MUMPS_SOURCE_DIR}/include
  ${MUMPS_SOURCE_DIR}/src
  ${MUMPS_SOURCE_DIR}/PORD/include
)

if(NOT WITH_MPI)
  include_directories(${MUMPS_SOURCE_DIR}/libseq)
endif()

# update sources on each release
# order and section shall match Makefile in MUMPS source

# OBJS_COMMON_MOD
set(
  COMMON_MOD
  src/ana_blk_m.F
  src/ana_omp_m.F
  src/ana_orderings_wrappers_m.F
  src/double_linked_list.F
  src/fac_asm_build_sort_index_m.F
  src/fac_asm_build_sort_index_ELT_m.F
  src/fac_descband_data_m.F
  src/fac_future_niv2_mod.F
  src/fac_maprow_data_m.F
  src/front_data_mgt_m.F
  src/lr_common.F
  src/lr_stats.F
  src/mumps_comm_buffer_common.F
  src/mumps_intr_types_common.F
  src/mumps_l0_omp_m.F
  src/mumps_load.F
  src/mumps_memory_mod.F
  src/mumps_ooc_common.F
  src/mumps_pivnul_mod.F
  src/mumps_static_mapping.F
  src/omp_tps_common_m.F
  src/sol_ds_common_m.F
  src/sol_omp_common_m.F
  src/tools_common_m.F
)

# OBJS_COMMON_OTHER
set(
  COMMON_OTHER
  src/ana_blk.F
  src/ana_orderings.F
  src/ana_set_ordering.F
  src/ana_AMDMF.F
  src/bcast_errors.F
  src/estim_flops.F
  src/mumps_type2_blocking.F
  src/mumps_version.F
  src/mumps_print_defined.F
  src/sol_common.F
  src/tools_common.F
)

# OBJS_C_COMMON
set(
  C_COMMON
  src/mumps_addr.c
  src/mumps_common.c
  src/mumps_config_file_C.c
  src/mumps_io.c
  src/mumps_io_basic.c
  src/mumps_io_thread.c
  src/mumps_io_err.c
  src/mumps_numa.c
  src/mumps_io_thread.c
  src/mumps_pord.c
  src/mumps_metis.c
  src/mumps_metis64.c
  src/mumps_metis_int.c
  src/mumps_scotch.c
  src/mumps_scotch64.c
  src/mumps_scotch_int.c
  src/mumps_config_file_C.c
  src/mumps_register_thread.c
  src/mumps_thread.c
  src/mumps_thread_affinity.c
  src/mumps_flytes.c
  src/mumps_save_restore_C.c
)

if(NOT WITH_MPI)
  set(COMMON_OTHER
    ${COMMON_OTHER}
    libseq/elapse.c
    libseq/mpic.c
    libseq/mpi.F
  )
endif()

add_library(mumps_common STATIC ${COMMON_MOD} ${COMMON_OTHER} ${C_COMMON})
target_compile_definitions(mumps_common PRIVATE -DAdd_)
# Hack to fix incorrect assumption that Windows=gfortran
target_compile_definitions(mumps_common PRIVATE -DMUMPS_CALL=__declspec\(dllexport\))
target_compile_definitions(mumps_common PRIVATE -DLIBSEQ_CALL=__declspec\(dllexport\))
if(MUMPS_ORDERINGS)
  target_compile_definitions(mumps_common PRIVATE ${MUMPS_ORDERINGS})
endif()

set(PORD_SOURCES
PORD/lib/graph.c
PORD/lib/gbipart.c
PORD/lib/gbisect.c
PORD/lib/ddcreate.c
PORD/lib/ddbisect.c
PORD/lib/nestdiss.c
PORD/lib/multisector.c
PORD/lib/gelim.c
PORD/lib/bucket.c
PORD/lib/tree.c
PORD/lib/symbfac.c
PORD/lib/interface.c
PORD/lib/sort.c
PORD/lib/minpriority.c
)
add_library(pord STATIC ${PORD_SOURCES})


foreach(ARITH s d c z)

# OBJS_MOD_ARITHDEP
set(
  ARITH_MOD
  src/${ARITH}ana_aux.F
  src/${ARITH}ana_aux_par.F
  src/${ARITH}ana_lr.F
  src/${ARITH}fac_asm_master_ELT_m.F
  src/${ARITH}fac_asm_master_m.F
  src/${ARITH}fac_compact_factors_m.F
  src/${ARITH}fac_front_aux.F
  src/${ARITH}fac_front_LU_type1.F
  src/${ARITH}fac_front_LU_type2.F
  src/${ARITH}fac_front_LDLT_type1.F
  src/${ARITH}fac_front_LDLT_type2.F
  src/${ARITH}fac_front_type2_aux.F
  src/${ARITH}fac_sispointers_m.F
  src/${ARITH}fac_lr.F
  src/${ARITH}fac_mem_dynamic.F
  src/${ARITH}fac_omp_m.F
  src/${ARITH}fac_par_m.F
  src/${ARITH}fac_sol_l0omp_m.F
  src/${ARITH}lr_core.F
  src/${ARITH}lr_type.F
  src/${ARITH}mumps_comm_buffer.F
  src/${ARITH}mumps_config_file.F
  src/${ARITH}mumps_intr_types.F
  src/${ARITH}mumps_lr_data_m.F
  src/${ARITH}mumps_mpi3_mod.F
  src/${ARITH}mumps_ooc_buffer.F
  src/${ARITH}mumps_ooc.F
  src/${ARITH}mumps_sol_es.F
  src/${ARITH}mumps_save_restore_files.F
  src/${ARITH}mumps_save_restore.F
  src/${ARITH}mumps_struc_def.F
  src/${ARITH}omp_tps_m.F
  src/${ARITH}sol_lr.F
  src/${ARITH}sol_omp_m.F
  src/${ARITH}static_ptr_m.F
)

# OBJS_OTHER
set(
  ARITH_OTHER
  src/${ARITH}ana_aux_ELT.F
  src/${ARITH}ana_dist_m.F
  src/${ARITH}ana_driver.F
  src/${ARITH}ana_LDLT_preprocess.F
  src/${ARITH}ana_reordertree.F
  src/${ARITH}arrowheads.F
  src/${ARITH}bcast_int.F
  src/${ARITH}end_driver.F
  src/${ARITH}fac_asm_ELT.F
  src/${ARITH}fac_asm.F
  src/${ARITH}fac_b.F
  src/${ARITH}fac_diag.F
  src/${ARITH}fac_distrib_distentry.F
  src/${ARITH}fac_dist_arrowheads_omp.F
  src/${ARITH}fac_distrib_ELT.F
  src/${ARITH}fac_driver.F
  src/${ARITH}fac_lastrtnelind.F
  src/${ARITH}fac_mem_alloc_cb.F
  src/${ARITH}fac_mem_compress_cb.F
  src/${ARITH}fac_mem_free_block_cb.F
  src/${ARITH}fac_mem_stack_aux.F
  src/${ARITH}fac_mem_stack.F
  src/${ARITH}fac_process_band.F
  src/${ARITH}fac_process_blfac_slave.F
  src/${ARITH}fac_process_blocfacto_LDLT.F
  src/${ARITH}fac_process_blocfacto.F
  src/${ARITH}fac_process_bf.F
  src/${ARITH}fac_process_end_facto_slave.F
  src/${ARITH}fac_process_contrib_type1.F
  src/${ARITH}fac_process_contrib_type2.F
  src/${ARITH}fac_process_contrib_type3.F
  src/${ARITH}fac_process_maprow.F
  src/${ARITH}fac_process_master2.F
  src/${ARITH}fac_process_message.F
  src/${ARITH}fac_process_root2slave.F
  src/${ARITH}fac_process_root2son.F
  src/${ARITH}fac_process_rtnelind.F
  src/${ARITH}fac_root_parallel.F
  src/${ARITH}fac_scalings.F
  src/${ARITH}fac_determinant.F
  src/${ARITH}fac_scalings_simScaleAbs.F
  src/${ARITH}fac_scalings_simScale_util.F
  src/${ARITH}fac_sol_pool.F
  src/${ARITH}fac_type3_symmetrize.F
  src/${ARITH}ini_defaults.F
  src/${ARITH}ini_driver.F
  src/mumps_c.c
  src/${ARITH}mumps_driver.F
  src/${ARITH}mumps_f77.F
  src/${ARITH}mumps_gpu.c
  src/${ARITH}mumps_iXamax.F
  src/${ARITH}ana_mtrans.F
  src/${ARITH}ooc_panel_piv.F
  src/${ARITH}rank_revealing.F
  src/${ARITH}sol_aux.F
  src/${ARITH}sol_bwd_aux.F
  src/${ARITH}sol_bwd.F
  src/${ARITH}sol_c.F
  src/${ARITH}sol_distrhs.F
  src/${ARITH}sol_distsol.F
  src/${ARITH}sol_driver.F
  src/${ARITH}sol_fwd_aux.F
  src/${ARITH}sol_fwd.F
  src/${ARITH}sol_matvec.F
  src/${ARITH}sol_root_parallel.F
  src/${ARITH}tools.F
  src/${ARITH}type3_root.F
)

set(ARITHLIB ${ARITH}mumps)
set(EXAMPLE examples/${ARITH}simpletest.F)

add_library(${ARITHLIB} SHARED ${ARITH_MOD} ${ARITH_OTHER})
set_target_properties(${ARITHLIB} PROPERTIES WINDOWS_EXPORT_ALL_SYMBOLS TRUE)
target_compile_definitions(${ARITHLIB} PUBLIC MUMPS_ARITH=MUMPS_ARITH_${ARITH})
# Hack to fix incorrect assumption that Windows=gfortran
target_compile_definitions(${ARITHLIB} PRIVATE -DAdd_)
target_compile_definitions(${ARITHLIB} PRIVATE -DMUMPS_CALL=__declspec\(dllexport\))
add_executable(${ARITH}simpletest ${EXAMPLE})
if(MUMPS_ORDERINGS)
  target_compile_definitions(${ARITHLIB} PRIVATE ${MUMPS_ORDERINGS})
endif()
target_link_libraries(${ARITHLIB} mumps_common pord ${ORDERING_LIBRARIES} ${SCALAPACK_LIBRARIES} ${LAPACK_LIBRARIES} ${BLAS_LIBRARIES} ${MPI_WIN_LIBRARIES})
target_link_libraries(${ARITH}simpletest ${ARITHLIB} mumps_common pord ${LAPACK_LIBRARIES} ${BLAS_LIBRARIES} ${MPI_WIN_LIBRARIES})
install(TARGETS ${ARITHLIB})
install(FILES include/${ARITH}mumps_struc.h include/${ARITH}mumps_c.h DESTINATION include)

endforeach(ARITH)
set(EXAMPLE examples/c_example.c)
add_executable(c_example ${EXAMPLE})
target_link_libraries(c_example dmumps mumps_common pord ${LAPACK_LIBRARIES} ${BLAS_LIBRARIES} ${MPI_WIN_LIBRARIES})
install(TARGETS mumps_common pord)
install(FILES include/mumps_c_types.h include/mumps_compat.h include/mumps_int_def.h DESTINATION include)
if(NOT WITH_MPI)
  install(FILES libseq/mpif.h DESTINATION include/mumps_seq)
  install(FILES libseq/mpi.h DESTINATION include/mumps_seq)
endif()
