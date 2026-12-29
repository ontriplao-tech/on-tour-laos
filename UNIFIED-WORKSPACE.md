# VAYGO Unified Workspace

Use workspace.html as the single company sign-in entry point.

The workspace reads the signed-in user's role from public.user_roles:
- ceo: CEO Office, Operations Admin, Staff Workspace, Hotel Partners, Service Providers, public site preview.
- admin: Operations Admin, Hotel Partners, Service Providers, public site preview.
- staff: Staff Workspace and public site preview.

The workspace shares the same Supabase Auth browser session with the embedded modules. Each module retains its own database-side authorization and RLS protections. Direct module URLs remain available for maintenance, but staff should use workspace.html.
