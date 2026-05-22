import firebase_admin
from firebase_admin import credentials, firestore, auth
import os

def initialize_firebase():
    # If the app is already initialized, don't initialize again
    if not firebase_admin._apps:
        # User must place serviceAccountKey.json in the backend folder
        cred_path = os.path.join(os.path.dirname(__file__), "serviceAccountKey.json")
        if os.path.exists(cred_path):
            cred = credentials.Certificate(cred_path)
            firebase_admin.initialize_app(cred)
        else:
            print(f"Warning: {cred_path} not found. Firebase Admin SDK will not work until you add it.")
            # We initialize without creds just to avoid crashing on import, 
            # but auth and firestore calls will fail if not using ADC.
            try:
                firebase_admin.initialize_app()
            except ValueError:
                pass

initialize_firebase()
db = firestore.client()
