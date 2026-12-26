export interface Env {
  STATE: KVNamespace;
  FCM_SERVICE_ACCOUNT_JSON: string;
  ADMIN_PUSH_KEY: string;
  FIREBASE_PROJECT_ID: string;
  NTFY_FEEDBACK_TOPIC?: string;
  NTFY_AUTH_TOKEN?: string;
  CLUB_CODE_SECRET?: string;
  VERCEL_CLUB_POSTERS_BLOB_TOKEN?: string;
}

export interface ServiceAccount {
  project_id: string;
  client_email: string;
  private_key: string;
}
