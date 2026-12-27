{
  lib,
  stdenv,
  buildPythonPackage,
  fetchPypi,

  # build-system
  setuptools,

  # tests
  pytestCheckHook,

  # extra tests
  openpyxl,
  pandas,
  xlrd,
}:
let
  self = buildPythonPackage (finalAttrs: {
    pname = "pyfakefs";
    version = "6.2.0";
    pyproject = true;

    src = fetchPypi {
      inherit (finalAttrs) pname version;
      hash = "sha256-5Zo220R79QnOnJerPRUQwIzFGJXFMRMlpWCl5bXcGUA=";
    };

    build-system = [ setuptools ];

    pythonImportsCheck = [ "pyfakefs" ];

    nativeCheckInputs = [
      pytestCheckHook
    ];

    enabledTestPaths = [
      "pyfakefs/tests"
    ];

    disabledTests = [
      "test_expand_root"
    ]
    ++ (lib.optionals stdenv.hostPlatform.isDarwin [
      # this test fails on darwin due to case-insensitive file system
      "test_rename_dir_to_existing_dir"
    ]);

    # HarmonyOS apps cannot make hard links or open / and /dev/full, and the
    # build user has no passwd entry.
    ${if stdenv.hostPlatform.isOHOS then "disabledTestPaths" else null} = [
      "pyfakefs/tests/fake_filesystem_vs_real_test.py::FakeFilesystemVsRealTest::test_hard_link_to_empty_file"
      "pyfakefs/tests/fake_filesystem_vs_real_test.py::FakeFilesystemVsRealTest::test_hard_link_to_real_file"
      "pyfakefs/tests/fake_filesystem_vs_real_test.py::FakeFilesystemVsRealTest::test_root_path"
      "pyfakefs/tests/fake_open_test.py::FakeFileOpenTest::test_pseudo_devices"
      "pyfakefs/tests/fake_pathlib_test.py::FakePathlibUsageInOsFunctionsTest::test_owner_and_group_posix"
    ];

    # Keep the big pandas 'extra' dependency outside the standard build: providing it enables only two additional tests
    # The other two members of the 'extra' group (xlrd and openpyxl) enable two more tests
    passthru.tests.extra = self.overridePythonAttrs (prevPythonAttrs: {
      nativeCheckInputs = prevPythonAttrs.nativeCheckInputs ++ [
        pandas
        xlrd
        openpyxl
      ];
    });

    meta = {
      description = "Fake file system that mocks the Python file system modules";
      homepage = "https://pytest-pyfakefs.readthedocs.io";
      changelog = "https://github.com/jmcgeheeiv/pyfakefs/blob/v${finalAttrs.version}/CHANGES.md";
      license = lib.licenses.asl20;
      maintainers = [ ];
    };
  });
in
self
