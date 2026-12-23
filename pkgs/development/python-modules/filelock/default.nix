{
  lib,
  buildPythonPackage,
  fetchFromGitHub,
  hatch-vcs,
  hatchling,
  pytest-asyncio,
  pytest-mock,
  pytest-timeout,
  pytestCheckHook,
  stdenv,
}:

buildPythonPackage (finalAttrs: {
  pname = "filelock";
  version = "4.2.4";
  pyproject = true;

  src = fetchFromGitHub {
    owner = "tox-dev";
    repo = "filelock";
    tag = finalAttrs.version;
    hash = "sha256-oN4nr4p/vPpg5620LEpqYILofYl2rpaPN5lJqySR6ZE=";
  };

  build-system = [
    hatch-vcs
    hatchling
  ];

  nativeCheckInputs = [
    pytest-asyncio
    pytest-mock
    pytest-timeout
    pytestCheckHook
  ];

  # The HarmonyOS app sandbox refuses hard links (EACCES), which the tests marked
  # requires_hard_links need; they skip those only where os.link is missing.
  ${if stdenv.hostPlatform.isOHOS then "postPatch" else null} = ''
    substituteInPlace tests/conftest.py \
      --replace-fail '    if not hasattr(os, "link"):' '    if True:'
  '';

  # HarmonyOS creates a regular file for open("missing/", O_CREAT) instead of
  # failing with EISDIR (Linux) or ENOENT (macOS).
  ${if stdenv.hostPlatform.isOHOS then "disabledTests" else null} = [
    "test_trailing_slash_path_raises_instead_of_retrying"
  ];

  pythonImportsCheck = [ "filelock" ];

  disabledTestPaths = [
    # Circular dependency with virtualenv
    "tests/test_virtualenv.py"
    # Very prone to timeouts on busy machines
    "tests/test_filelock.py"
    "tests/test_read_write.py"
  ];

  doCheck = !stdenv.hostPlatform.isFreeBSD;

  meta = {
    changelog = "https://github.com/tox-dev/filelock/blob/${finalAttrs.src.tag}/docs/changelog.rst";
    description = "Platform independent file lock for Python";
    homepage = "https://github.com/benediktschmitt/py-filelock";
    license = lib.licenses.mit;
    maintainers = [ ];
  };
})
