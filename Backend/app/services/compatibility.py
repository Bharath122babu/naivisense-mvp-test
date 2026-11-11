"""Non-secret fleet compatibility identity for readiness/release verification."""
import hashlib,json
from dataclasses import asdict
from ..schema_version import CURRENT_REVISION


def identity(settings):
    value={'schema':CURRENT_REVISION,'job_contract':'reference-intents-v2','context_contract':'care-context-v1',
           'metric_contract':'care-progress-v2','media_backend':settings.media_storage_backend,
           'generation_provider':settings.ai_generation_provider,
           'clinical_ai_enabled':settings.ai_clinical_tasks_enabled,
           'embedding_model':settings.gemini_embedding_model,'embedding_dimensions':settings.gemini_embedding_dimensions,
           'generation_model':getattr(settings,settings.ai_generation_provider+'_model'),
           'release_commit':settings.release_commit or None}
    # Only the final digest is disclosed; connection credentials and keys remain
    # private, while mismatched destinations/key versions still change identity.
    value['configuration_fingerprint']=hashlib.sha256(json.dumps(asdict(settings),sort_keys=True).encode()).hexdigest()
    return value
