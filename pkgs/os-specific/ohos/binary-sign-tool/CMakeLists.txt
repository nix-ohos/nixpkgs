cmake_minimum_required(VERSION 3.16)
project(binary-sign-tool CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

find_package(OpenSSL REQUIRED)
find_path(ELFIO_INCLUDE_DIR elfio.hpp PATH_SUFFIXES elfio REQUIRED)
find_path(CJSON_INCLUDE_DIR cJSON.h PATH_SUFFIXES cjson REQUIRED)
find_library(CJSON_LIBRARY cjson REQUIRED)
find_path(SECUREC_INCLUDE_DIR securec.h REQUIRED)
find_library(SECUREC_LIBRARY boundscheck REQUIRED)

set(bst binary_sign_tool)
set(cpp hapsigntool_cpp)

# binary_sign_tool/BUILD.gn and the .gni files it imports.
add_executable(binary-sign-tool
  ${bst}/main.cpp
  ${bst}/api/src/sign_tool_service_impl.cpp
  # utils
  ${cpp}/utils/src/verify_cert_openssl_utils.cpp
  ${bst}/utils/src/file_utils.cpp
  ${cpp}/utils/src/key_store_helper.cpp
  ${cpp}/utils/src/string_utils.cpp
  ${cpp}/utils/src/verify_hap_openssl_utils.cpp
  ${bst}/utils/src/compare_elf.cpp
  # codesigning
  ${bst}/codesigning/fsverity/src/fs_verity_descriptor.cpp
  ${cpp}/codesigning/fsverity/src/fs_verity_digest.cpp
  ${bst}/codesigning/fsverity/src/fs_verity_generator.cpp
  ${cpp}/codesigning/fsverity/src/fs_verity_hash_algorithm.cpp
  ${bst}/codesigning/fsverity/src/merkle_tree_builder.cpp
  ${cpp}/codesigning/fsverity/src/fs_verity_descriptor_with_sign.cpp
  ${cpp}/codesigning/utils/src/fs_digest_utils.cpp
  ${cpp}/codesigning/utils/src/cms_utils.cpp
  ${cpp}/codesigning/sign/src/bc_signeddata_generator.cpp
  ${bst}/codesigning/sign/src/code_signing.cpp
  # common
  ${cpp}/common/src/byte_buffer.cpp
  ${cpp}/common/src/digest_parameter.cpp
  ${cpp}/common/src/digest_common.cpp
  ${cpp}/common/src/localization_adapter.cpp
  ${bst}/common/src/options.cpp
  # hap
  ${cpp}/hap/config/src/signer_config.cpp
  ${cpp}/hap/entity/src/content_digest_algorithm.cpp
  ${bst}/hap/entity/src/param_constants.cpp
  ${cpp}/hap/entity/src/signature_algorithm_helper.cpp
  ${bst}/hap/provider/src/self_sign_sign_provider.cpp
  ${bst}/hap/provider/src/local_sign_provider.cpp
  ${cpp}/hap/provider/src/remote_sign_provider.cpp
  ${bst}/hap/provider/src/sign_provider.cpp
  ${bst}/hap/sign/src/sign_elf.cpp
  ${bst}/hap/verify/src/verify_elf.cpp
  ${cpp}/hap/utils/src/dynamic_lib_handle.cpp
  ${bst}/hap/sign/src/bc_pkcs7_generator.cpp
  # profile
  ${bst}/profile/src/profile_info.cpp
  ${cpp}/profile/src/profile_verify.cpp
  ${cpp}/profile/src/pkcs7_data.cpp
  ${bst}/profile/src/profile_sign_tool.cpp
  # signer
  ${cpp}/signer/src/local_signer.cpp
  ${cpp}/signer/src/signer_factory.cpp
  # cmd
  ${bst}/cmd/src/cmd_util.cpp
  ${bst}/cmd/src/params_run_tool.cpp
  ${bst}/cmd/src/params_trust_list.cpp
  ${cpp}/cmd/src/params.cpp
)

target_include_directories(binary-sign-tool PRIVATE
  ${bst}/api/include
  ${bst}/utils/include ${cpp}/utils/include
  ${bst}/codesigning/fsverity/include ${bst}/codesigning/sign/include
  ${cpp}/codesigning/sign/include ${cpp}/codesigning/utils/include
  ${cpp}/codesigning/fsverity/include
  ${bst}/common/include ${cpp}/common/include
  ${bst}/hap/verify/include ${cpp}/hap/verify/include ${cpp}/hap/config/include
  ${bst}/hap/entity/include ${bst}/hap/provider/include ${bst}/hap/sign/include
  ${bst}/hap/utils/include
  ${cpp}/profile/include
  ${cpp}/signer/include
  ${bst}/cmd/include ${cpp}/cmd/include
  ${ELFIO_INCLUDE_DIR} ${CJSON_INCLUDE_DIR} ${SECUREC_INCLUDE_DIR}
)

# The sources rely on <cstdint> arriving through other headers.
target_compile_options(binary-sign-tool PRIVATE -fno-rtti -include cstdint)
target_link_libraries(binary-sign-tool PRIVATE
  OpenSSL::SSL OpenSSL::Crypto ${CJSON_LIBRARY} ${SECUREC_LIBRARY} ${CMAKE_DL_LIBS})

install(TARGETS binary-sign-tool RUNTIME DESTINATION bin)
