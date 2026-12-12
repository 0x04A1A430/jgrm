#!/usr/bin/env python3
"""Produce a copy of build-system/fake-codesigning whose provisioning profiles carry the
fork's own bundle identifier prefix (app.jgrm) instead of ph.telegra.Telegraph.

The profiles keep their Apple-issued structure; only the identifier strings inside the plist
are rewritten and the profile is re-signed with the self-signed certificate from
fake-codesigning, exactly the way Make.py generate-verification-profiles does it.
"""

import os
import re
import shutil
import sys
import tempfile

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), 'Make'))

from BuildEnvironment import run_executable_with_output
from GenerateProfiles import (
    cleanup_temp_keychain,
    get_certificate_base64_from_p12,
    get_signing_identity_from_p12,
    setup_temp_keychain,
)

SOURCE_DIRECTORY = 'build-system/fake-codesigning'
DESTINATION_DIRECTORY = 'ci-fake-codesigning'
OLD_IDENTIFIER = 'ph.telegra.Telegraph'
NEW_IDENTIFIER = 'app.jgrm'


def patch_profile(source, destination, certificate_data, signing_identity, keychain_name):
    parsed_plist_text = run_executable_with_output('security', arguments=['cms', '-D', '-i', source], check_result=True)
    patch_count = parsed_plist_text.count(OLD_IDENTIFIER)
    parsed_plist_text = parsed_plist_text.replace(OLD_IDENTIFIER, NEW_IDENTIFIER)
    parsed_plist_text, expiration_count = re.subn(
        r'(<key>ExpirationDate</key>\s*<date>)[^<]*(</date>)',
        r'\g<1>2035-01-01T00:00:00Z\g<2>',
        parsed_plist_text
    )
    if expiration_count == 0:
        print('warning: ExpirationDate not found in {}'.format(source))

    parsed_plist_file = tempfile.mktemp()
    with open(parsed_plist_file, 'w+') as file:
        file.write(parsed_plist_text)

    while True:
        result = run_executable_with_output('plutil', arguments=['-remove', 'DeveloperCertificates.0', parsed_plist_file], check_result=False)
        if result is None or 'Could not' in str(result) or result == '':
            check = run_executable_with_output('plutil', arguments=['-extract', 'DeveloperCertificates.0', 'raw', parsed_plist_file], check_result=False)
            if check is None or 'Could not' in str(check):
                break

    run_executable_with_output('plutil', arguments=['-insert', 'DeveloperCertificates.0', '-data', certificate_data, parsed_plist_file])
    run_executable_with_output('plutil', arguments=['-remove', 'DER-Encoded-Profile', parsed_plist_file])

    run_executable_with_output('security', arguments=[
        'cms', '-S', '-k', keychain_name, '-N', signing_identity, '-i', parsed_plist_file, '-o', destination
    ], check_result=True)

    os.unlink(parsed_plist_file)
    return patch_count


def main():
    certs_path = os.path.join(SOURCE_DIRECTORY, 'certs')
    profiles_path = os.path.join(SOURCE_DIRECTORY, 'profiles')
    p12_path = os.path.join(certs_path, 'SelfSigned.p12')

    if not os.path.exists(p12_path):
        print('{} does not exist'.format(p12_path))
        return 1

    if os.path.exists(DESTINATION_DIRECTORY):
        shutil.rmtree(DESTINATION_DIRECTORY)
    os.makedirs(os.path.join(DESTINATION_DIRECTORY, 'certs'))
    os.makedirs(os.path.join(DESTINATION_DIRECTORY, 'profiles'))

    for name in os.listdir(certs_path):
        shutil.copyfile(os.path.join(certs_path, name), os.path.join(DESTINATION_DIRECTORY, 'certs', name))

    certificate_data = get_certificate_base64_from_p12(p12_path, '')
    signing_identity = get_signing_identity_from_p12(p12_path, '')
    if not signing_identity:
        print('Could not extract signing identity from {}'.format(p12_path))
        return 1

    keychain_name = setup_temp_keychain(p12_path, '')
    try:
        for name in sorted(os.listdir(profiles_path)):
            if not name.endswith('.mobileprovision'):
                continue
            count = patch_profile(
                os.path.join(profiles_path, name),
                os.path.join(DESTINATION_DIRECTORY, 'profiles', name),
                certificate_data,
                signing_identity,
                keychain_name
            )
            print('{}: {} identifier(s) rewritten'.format(name, count))
    finally:
        cleanup_temp_keychain(keychain_name)

    return 0


if __name__ == '__main__':
    sys.exit(main())
