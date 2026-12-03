"""Register the bundled trusted model once, without moving an existing alias."""
import argparse
import sys

import mlflow
from mlflow import MlflowClient
from mlflow.exceptions import MlflowException

import register_candidate


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--tracking-uri', required=True)
    parser.add_argument('--model-name', required=True)
    parser.add_argument('--alias', required=True)
    parser.add_argument('--checkpoint', required=True)
    parser.add_argument('--check-only', action='store_true')
    args = parser.parse_args()

    mlflow.set_tracking_uri(args.tracking_uri)
    client = MlflowClient()
    try:
        registered = client.get_registered_model(args.model_name)
    except MlflowException as exc:
        if exc.error_code != 'RESOURCE_DOES_NOT_EXIST':
            raise
        registered = None

    if registered is not None and args.alias in (registered.aliases or {}):
        version = client.get_model_version_by_alias(args.model_name, args.alias)
        if version.status != 'READY':
            raise RuntimeError(f'Existing model version {version.version} is not READY')
        print(f'Reusing {args.model_name}@{args.alias} (v{version.version})')
        return

    if args.check_only:
        raise RuntimeError('Model alias missing; enable registration or register manually.')

    # Existing registration script performs the actual packaging and upload.
    sys.argv = [
        'register_candidate.py', '--checkpoint', args.checkpoint,
        '--tracking-uri', args.tracking_uri, '--model-name', args.model_name,
        '--alias', args.alias,
    ]
    register_candidate.main()
    version = client.get_model_version_by_alias(args.model_name, args.alias)
    if version.status != 'READY':
        raise RuntimeError('Registered model is not READY')
    print(f'Available: {args.model_name}@{args.alias} (v{version.version})')


if __name__ == '__main__':
    main()
