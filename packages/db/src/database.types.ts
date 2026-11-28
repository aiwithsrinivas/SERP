// GENERATED FILE: do not edit by hand. Regenerate with `pnpm db:types`.
// Source: PGlite catalog after applying supabase/migrations (tools/db-harness/src/gen-types.ts).
// Shape matches `supabase gen types typescript`; replace with the CLI output once Docker is available (ADR-20).

export type Json = string | number | boolean | null | { [key: string]: Json | undefined } | Json[];

export type Database = {
  "public": {
    Tables: {
      [_ in never]: never;
    };
    Views: {
      [_ in never]: never;
    };
    Functions: {
      [_ in never]: never;
    };
    Enums: {
      [_ in never]: never;
    };
    CompositeTypes: {
      [_ in never]: never;
    };
  };
  "core": {
    Tables: {
      "delegation_policies": {
        Row: {
          "id": string;
          "capability": string;
          "grantee_role_id": string;
          "district_id": string | null;
          "effect": string;
          "limits": Json;
          "valid_from": string | null;
          "valid_to": string | null;
          "reason": string | null;
          "created_at": string;
          "created_by": string | null;
          "updated_at": string;
          "updated_by": string | null;
          "row_version": number;
          "deleted_at": string | null;
        };
        Insert: {
          "id"?: string;
          "capability": string;
          "grantee_role_id": string;
          "district_id"?: string | null;
          "effect": string;
          "limits"?: Json;
          "valid_from"?: string | null;
          "valid_to"?: string | null;
          "reason"?: string | null;
          "created_at"?: string;
          "created_by"?: string | null;
          "updated_at"?: string;
          "updated_by"?: string | null;
          "row_version"?: number;
          "deleted_at"?: string | null;
        };
        Update: {
          "id"?: string;
          "capability"?: string;
          "grantee_role_id"?: string;
          "district_id"?: string | null;
          "effect"?: string;
          "limits"?: Json;
          "valid_from"?: string | null;
          "valid_to"?: string | null;
          "reason"?: string | null;
          "created_at"?: string;
          "created_by"?: string | null;
          "updated_at"?: string;
          "updated_by"?: string | null;
          "row_version"?: number;
          "deleted_at"?: string | null;
        };
        Relationships: [
          {
            foreignKeyName: "delegation_policies_district_id_fkey";
            columns: ["district_id"];
            isOneToOne: false;
            referencedRelation: "districts";
            referencedColumns: ["id"];
          },
        ];
      };
      "district_domains": {
        Row: {
          "hostname": string;
          "district_id": string;
          "is_primary": boolean;
          "status": string;
          "created_at": string;
          "created_by": string | null;
          "updated_at": string;
          "updated_by": string | null;
          "row_version": number;
          "deleted_at": string | null;
        };
        Insert: {
          "hostname": string;
          "district_id": string;
          "is_primary"?: boolean;
          "status"?: string;
          "created_at"?: string;
          "created_by"?: string | null;
          "updated_at"?: string;
          "updated_by"?: string | null;
          "row_version"?: number;
          "deleted_at"?: string | null;
        };
        Update: {
          "hostname"?: string;
          "district_id"?: string;
          "is_primary"?: boolean;
          "status"?: string;
          "created_at"?: string;
          "created_by"?: string | null;
          "updated_at"?: string;
          "updated_by"?: string | null;
          "row_version"?: number;
          "deleted_at"?: string | null;
        };
        Relationships: [
          {
            foreignKeyName: "district_domains_district_id_fkey";
            columns: ["district_id"];
            isOneToOne: true;
            referencedRelation: "districts";
            referencedColumns: ["id"];
          },
        ];
      };
      "district_modules": {
        Row: {
          "id": string;
          "district_id": string;
          "module_key": string;
          "status": string;
          "settings": Json;
          "created_at": string;
          "created_by": string | null;
          "updated_at": string;
          "updated_by": string | null;
          "row_version": number;
          "deleted_at": string | null;
        };
        Insert: {
          "id"?: string;
          "district_id": string;
          "module_key": string;
          "status"?: string;
          "settings"?: Json;
          "created_at"?: string;
          "created_by"?: string | null;
          "updated_at"?: string;
          "updated_by"?: string | null;
          "row_version"?: number;
          "deleted_at"?: string | null;
        };
        Update: {
          "id"?: string;
          "district_id"?: string;
          "module_key"?: string;
          "status"?: string;
          "settings"?: Json;
          "created_at"?: string;
          "created_by"?: string | null;
          "updated_at"?: string;
          "updated_by"?: string | null;
          "row_version"?: number;
          "deleted_at"?: string | null;
        };
        Relationships: [
          {
            foreignKeyName: "district_modules_district_id_fkey";
            columns: ["district_id"];
            isOneToOne: false;
            referencedRelation: "districts";
            referencedColumns: ["id"];
          },
          {
            foreignKeyName: "district_modules_module_key_fkey";
            columns: ["module_key"];
            isOneToOne: false;
            referencedRelation: "modules";
            referencedColumns: ["key"];
          },
        ];
      };
      "districts": {
        Row: {
          "id": string;
          "code": string;
          "name_en": string;
          "name_te": string | null;
          "lgd_code": string;
          "status": string;
          "branding": Json;
          "contact": Json;
          "default_locale": string;
          "source_system": string | null;
          "source_record_id": string | null;
          "created_at": string;
          "created_by": string | null;
          "updated_at": string;
          "updated_by": string | null;
          "row_version": number;
          "deleted_at": string | null;
          "status_reason": string | null;
          "status_changed_at": string | null;
          "status_changed_by": string | null;
          "onboarded_at": string | null;
          "onboarded_by": string | null;
        };
        Insert: {
          "id"?: string;
          "code": string;
          "name_en": string;
          "name_te"?: string | null;
          "lgd_code": string;
          "status"?: string;
          "branding"?: Json;
          "contact"?: Json;
          "default_locale"?: string;
          "source_system"?: string | null;
          "source_record_id"?: string | null;
          "created_at"?: string;
          "created_by"?: string | null;
          "updated_at"?: string;
          "updated_by"?: string | null;
          "row_version"?: number;
          "deleted_at"?: string | null;
          "status_reason"?: string | null;
          "status_changed_at"?: string | null;
          "status_changed_by"?: string | null;
          "onboarded_at"?: string | null;
          "onboarded_by"?: string | null;
        };
        Update: {
          "id"?: string;
          "code"?: string;
          "name_en"?: string;
          "name_te"?: string | null;
          "lgd_code"?: string;
          "status"?: string;
          "branding"?: Json;
          "contact"?: Json;
          "default_locale"?: string;
          "source_system"?: string | null;
          "source_record_id"?: string | null;
          "created_at"?: string;
          "created_by"?: string | null;
          "updated_at"?: string;
          "updated_by"?: string | null;
          "row_version"?: number;
          "deleted_at"?: string | null;
          "status_reason"?: string | null;
          "status_changed_at"?: string | null;
          "status_changed_by"?: string | null;
          "onboarded_at"?: string | null;
          "onboarded_by"?: string | null;
        };
        Relationships: [
        ];
      };
      "feature_flags": {
        Row: {
          "id": string;
          "key": string;
          "district_id": string | null;
          "module_key": string | null;
          "enabled": boolean;
          "name_en": string | null;
          "name_te": string | null;
          "description_en": string | null;
          "description_te": string | null;
          "district_override": boolean;
          "reason": string | null;
          "record_status": string;
          "source_system": string;
          "source_record_id": string | null;
          "created_at": string;
          "created_by": string | null;
          "updated_at": string;
          "updated_by": string | null;
          "row_version": number;
          "deleted_at": string | null;
        };
        Insert: {
          "id"?: string;
          "key": string;
          "district_id"?: string | null;
          "module_key"?: string | null;
          "enabled"?: boolean;
          "name_en"?: string | null;
          "name_te"?: string | null;
          "description_en"?: string | null;
          "description_te"?: string | null;
          "district_override"?: boolean;
          "reason"?: string | null;
          "record_status"?: string;
          "source_system"?: string;
          "source_record_id"?: string | null;
          "created_at"?: string;
          "created_by"?: string | null;
          "updated_at"?: string;
          "updated_by"?: string | null;
          "row_version"?: number;
          "deleted_at"?: string | null;
        };
        Update: {
          "id"?: string;
          "key"?: string;
          "district_id"?: string | null;
          "module_key"?: string | null;
          "enabled"?: boolean;
          "name_en"?: string | null;
          "name_te"?: string | null;
          "description_en"?: string | null;
          "description_te"?: string | null;
          "district_override"?: boolean;
          "reason"?: string | null;
          "record_status"?: string;
          "source_system"?: string;
          "source_record_id"?: string | null;
          "created_at"?: string;
          "created_by"?: string | null;
          "updated_at"?: string;
          "updated_by"?: string | null;
          "row_version"?: number;
          "deleted_at"?: string | null;
        };
        Relationships: [
          {
            foreignKeyName: "feature_flags_district_id_fkey";
            columns: ["district_id"];
            isOneToOne: false;
            referencedRelation: "districts";
            referencedColumns: ["id"];
          },
        ];
      };
      "modules": {
        Row: {
          "key": string;
          "name_en": string;
          "name_te": string | null;
          "kind": string;
          "is_core": boolean;
          "depends_on": string[];
          "version": string;
          "record_status": string;
          "created_at": string;
          "created_by": string | null;
          "updated_at": string;
          "updated_by": string | null;
          "row_version": number;
          "deleted_at": string | null;
        };
        Insert: {
          "key": string;
          "name_en": string;
          "name_te"?: string | null;
          "kind": string;
          "is_core"?: boolean;
          "depends_on"?: string[];
          "version"?: string;
          "record_status"?: string;
          "created_at"?: string;
          "created_by"?: string | null;
          "updated_at"?: string;
          "updated_by"?: string | null;
          "row_version"?: number;
          "deleted_at"?: string | null;
        };
        Update: {
          "key"?: string;
          "name_en"?: string;
          "name_te"?: string | null;
          "kind"?: string;
          "is_core"?: boolean;
          "depends_on"?: string[];
          "version"?: string;
          "record_status"?: string;
          "created_at"?: string;
          "created_by"?: string | null;
          "updated_at"?: string;
          "updated_by"?: string | null;
          "row_version"?: number;
          "deleted_at"?: string | null;
        };
        Relationships: [
        ];
      };
      "settings": {
        Row: {
          "id": string;
          "key": string;
          "district_id": string | null;
          "value": Json;
          "description": string | null;
          "created_at": string;
          "created_by": string | null;
          "updated_at": string;
          "updated_by": string | null;
          "row_version": number;
          "deleted_at": string | null;
        };
        Insert: {
          "id"?: string;
          "key": string;
          "district_id"?: string | null;
          "value": Json;
          "description"?: string | null;
          "created_at"?: string;
          "created_by"?: string | null;
          "updated_at"?: string;
          "updated_by"?: string | null;
          "row_version"?: number;
          "deleted_at"?: string | null;
        };
        Update: {
          "id"?: string;
          "key"?: string;
          "district_id"?: string | null;
          "value"?: Json;
          "description"?: string | null;
          "created_at"?: string;
          "created_by"?: string | null;
          "updated_at"?: string;
          "updated_by"?: string | null;
          "row_version"?: number;
          "deleted_at"?: string | null;
        };
        Relationships: [
          {
            foreignKeyName: "settings_district_id_fkey";
            columns: ["district_id"];
            isOneToOne: false;
            referencedRelation: "districts";
            referencedColumns: ["id"];
          },
        ];
      };
    };
    Views: {
      [_ in never]: never;
    };
    Functions: {
      "capability_name": {
        Args: { "p_capability": string };
        Returns: unknown[];
      };
      "delegable_capability": {
        Args: { "p_capability": string };
        Returns: boolean;
      };
      "delegated_roles": {
        Args: { "p_capability": string; "p_district_id": string };
        Returns: Json;
      };
      "district_profile_problem": {
        Args: { "p_kind": string; "p_value": Json };
        Returns: string;
      };
      "feature_enabled": {
        Args: { "p_key": string; "p_district_id": string };
        Returns: boolean;
      };
      "maintenance_mode": {
        Args: { "p_district_id": string };
        Returns: string;
      };
      "module_status": {
        Args: { "p_module_key": string; "p_district_id": string };
        Returns: string;
      };
      "recycle_deleted_parent": {
        Args: { "p_table": string; "p_id": string };
        Returns: string;
      };
      "recycle_purge": {
        Args: { "p_district_id": string; "p_table": string; "p_id": string; "p_confirm": string };
        Returns: string;
      };
      "recycle_purge_due": {
        Args: { "p_now"?: unknown };
        Returns: Json;
      };
      "recycle_purge_row": {
        Args: { "p_table": string; "p_id": string };
        Returns: string;
      };
      "recycle_retention_days": {
        Args: { "p_district_id": string };
        Returns: number;
      };
      "recycle_rolled_back_import": {
        Args: { "p_table": string; "p_id": string };
        Returns: boolean;
      };
      "recycle_union_sql": {
        Args: { "p_table": string };
        Returns: string;
      };
      "setting": {
        Args: { "p_key": string; "p_district_id"?: string };
        Returns: Json;
      };
      "setting_history": {
        Args: { "p_district_id": string; "p_key": string };
        Returns: unknown[];
      };
      "setting_value_problem": {
        Args: { "p_key": string; "p_value": Json };
        Returns: string;
      };
    };
    Enums: {
      "data_class": "public" | "internal" | "restricted" | "sensitive";
      "trust_level": "reference" | "reported" | "verified" | "approved" | "published";
    };
    CompositeTypes: {
      [_ in never]: never;
    };
  };
  "geo": {
    Tables: {
      "geo_units": {
        Row: {
          "id": string;
          "district_id": string;
          "level": string;
          "parent_id": string | null;
          "path": string;
          "code": string;
          "lgd_code": string | null;
          "name_en": string;
          "name_te": string | null;
          "valid_from": string | null;
          "valid_to": string | null;
          "record_status": string;
          "trust_level": Database["core"]["Enums"]["trust_level"];
          "data_class": Database["core"]["Enums"]["data_class"];
          "source_system": string | null;
          "source_record_id": string | null;
          "import_batch_id": string | null;
          "created_at": string;
          "created_by": string | null;
          "updated_at": string;
          "updated_by": string | null;
          "row_version": number;
          "deleted_at": string | null;
        };
        Insert: {
          "id"?: string;
          "district_id": string;
          "level": string;
          "parent_id"?: string | null;
          "path": string;
          "code": string;
          "lgd_code"?: string | null;
          "name_en": string;
          "name_te"?: string | null;
          "valid_from"?: string | null;
          "valid_to"?: string | null;
          "record_status"?: string;
          "trust_level"?: Database["core"]["Enums"]["trust_level"];
          "data_class"?: Database["core"]["Enums"]["data_class"];
          "source_system"?: string | null;
          "source_record_id"?: string | null;
          "import_batch_id"?: string | null;
          "created_at"?: string;
          "created_by"?: string | null;
          "updated_at"?: string;
          "updated_by"?: string | null;
          "row_version"?: number;
          "deleted_at"?: string | null;
        };
        Update: {
          "id"?: string;
          "district_id"?: string;
          "level"?: string;
          "parent_id"?: string | null;
          "path"?: string;
          "code"?: string;
          "lgd_code"?: string | null;
          "name_en"?: string;
          "name_te"?: string | null;
          "valid_from"?: string | null;
          "valid_to"?: string | null;
          "record_status"?: string;
          "trust_level"?: Database["core"]["Enums"]["trust_level"];
          "data_class"?: Database["core"]["Enums"]["data_class"];
          "source_system"?: string | null;
          "source_record_id"?: string | null;
          "import_batch_id"?: string | null;
          "created_at"?: string;
          "created_by"?: string | null;
          "updated_at"?: string;
          "updated_by"?: string | null;
          "row_version"?: number;
          "deleted_at"?: string | null;
        };
        Relationships: [
          {
            foreignKeyName: "geo_units_parent_id_fkey";
            columns: ["parent_id"];
            isOneToOne: false;
            referencedRelation: "geo_units";
            referencedColumns: ["id"];
          },
        ];
      };
    };
    Views: {
      [_ in never]: never;
    };
    Functions: {
      [_ in never]: never;
    };
    Enums: {
      [_ in never]: never;
    };
    CompositeTypes: {
      [_ in never]: never;
    };
  };
  "iam": {
    Tables: {
      "invitations": {
        Row: {
          "id": string;
          "district_id": string;
          "geo_unit_id": string | null;
          "geo_path": string | null;
          "email": string;
          "full_name": string | null;
          "role_id": string;
          "token_hash": string;
          "expires_at": string;
          "status": string;
          "invited_by": string | null;
          "accepted_at": string | null;
          "accepted_user_id": string | null;
          "record_status": string;
          "trust_level": Database["core"]["Enums"]["trust_level"];
          "data_class": Database["core"]["Enums"]["data_class"];
          "source_system": string;
          "source_record_id": string | null;
          "import_batch_id": string | null;
          "created_at": string;
          "created_by": string | null;
          "updated_at": string;
          "updated_by": string | null;
          "row_version": number;
          "deleted_at": string | null;
        };
        Insert: {
          "id"?: string;
          "district_id": string;
          "geo_unit_id"?: string | null;
          "geo_path"?: string | null;
          "email": string;
          "full_name"?: string | null;
          "role_id": string;
          "token_hash": string;
          "expires_at": string;
          "status"?: string;
          "invited_by"?: string | null;
          "accepted_at"?: string | null;
          "accepted_user_id"?: string | null;
          "record_status"?: string;
          "trust_level"?: Database["core"]["Enums"]["trust_level"];
          "data_class"?: Database["core"]["Enums"]["data_class"];
          "source_system"?: string;
          "source_record_id"?: string | null;
          "import_batch_id"?: string | null;
          "created_at"?: string;
          "created_by"?: string | null;
          "updated_at"?: string;
          "updated_by"?: string | null;
          "row_version"?: number;
          "deleted_at"?: string | null;
        };
        Update: {
          "id"?: string;
          "district_id"?: string;
          "geo_unit_id"?: string | null;
          "geo_path"?: string | null;
          "email"?: string;
          "full_name"?: string | null;
          "role_id"?: string;
          "token_hash"?: string;
          "expires_at"?: string;
          "status"?: string;
          "invited_by"?: string | null;
          "accepted_at"?: string | null;
          "accepted_user_id"?: string | null;
          "record_status"?: string;
          "trust_level"?: Database["core"]["Enums"]["trust_level"];
          "data_class"?: Database["core"]["Enums"]["data_class"];
          "source_system"?: string;
          "source_record_id"?: string | null;
          "import_batch_id"?: string | null;
          "created_at"?: string;
          "created_by"?: string | null;
          "updated_at"?: string;
          "updated_by"?: string | null;
          "row_version"?: number;
          "deleted_at"?: string | null;
        };
        Relationships: [
          {
            foreignKeyName: "invitations_role_id_fkey";
            columns: ["role_id"];
            isOneToOne: false;
            referencedRelation: "roles";
            referencedColumns: ["id"];
          },
        ];
      };
      "permissions": {
        Row: {
          "code": string;
          "module_key": string;
          "action": string;
          "description": string;
          "created_at": string;
          "created_by": string | null;
          "updated_at": string;
          "updated_by": string | null;
          "row_version": number;
          "deleted_at": string | null;
        };
        Insert: {
          "code": string;
          "module_key": string;
          "action": string;
          "description": string;
          "created_at"?: string;
          "created_by"?: string | null;
          "updated_at"?: string;
          "updated_by"?: string | null;
          "row_version"?: number;
          "deleted_at"?: string | null;
        };
        Update: {
          "code"?: string;
          "module_key"?: string;
          "action"?: string;
          "description"?: string;
          "created_at"?: string;
          "created_by"?: string | null;
          "updated_at"?: string;
          "updated_by"?: string | null;
          "row_version"?: number;
          "deleted_at"?: string | null;
        };
        Relationships: [
        ];
      };
      "profiles": {
        Row: {
          "id": string;
          "full_name": string | null;
          "email": string | null;
          "preferred_locale": string | null;
          "status": string;
          "created_at": string;
          "created_by": string | null;
          "updated_at": string;
          "updated_by": string | null;
          "row_version": number;
          "deleted_at": string | null;
          "must_change_password": boolean;
          "temporary_password_at": string | null;
          "office_phone": string | null;
        };
        Insert: {
          "id": string;
          "full_name"?: string | null;
          "email"?: string | null;
          "preferred_locale"?: string | null;
          "status"?: string;
          "created_at"?: string;
          "created_by"?: string | null;
          "updated_at"?: string;
          "updated_by"?: string | null;
          "row_version"?: number;
          "deleted_at"?: string | null;
          "must_change_password"?: boolean;
          "temporary_password_at"?: string | null;
          "office_phone"?: string | null;
        };
        Update: {
          "id"?: string;
          "full_name"?: string | null;
          "email"?: string | null;
          "preferred_locale"?: string | null;
          "status"?: string;
          "created_at"?: string;
          "created_by"?: string | null;
          "updated_at"?: string;
          "updated_by"?: string | null;
          "row_version"?: number;
          "deleted_at"?: string | null;
          "must_change_password"?: boolean;
          "temporary_password_at"?: string | null;
          "office_phone"?: string | null;
        };
        Relationships: [
        ];
      };
      "role_permissions": {
        Row: {
          "role_id": string;
          "permission_code": string;
          "created_at": string;
          "created_by": string | null;
          "updated_at": string;
          "updated_by": string | null;
          "row_version": number;
          "deleted_at": string | null;
        };
        Insert: {
          "role_id": string;
          "permission_code": string;
          "created_at"?: string;
          "created_by"?: string | null;
          "updated_at"?: string;
          "updated_by"?: string | null;
          "row_version"?: number;
          "deleted_at"?: string | null;
        };
        Update: {
          "role_id"?: string;
          "permission_code"?: string;
          "created_at"?: string;
          "created_by"?: string | null;
          "updated_at"?: string;
          "updated_by"?: string | null;
          "row_version"?: number;
          "deleted_at"?: string | null;
        };
        Relationships: [
          {
            foreignKeyName: "role_permissions_permission_code_fkey";
            columns: ["permission_code"];
            isOneToOne: false;
            referencedRelation: "permissions";
            referencedColumns: ["code"];
          },
          {
            foreignKeyName: "role_permissions_role_id_fkey";
            columns: ["role_id"];
            isOneToOne: false;
            referencedRelation: "roles";
            referencedColumns: ["id"];
          },
        ];
      };
      "roles": {
        Row: {
          "id": string;
          "key": string;
          "district_id": string | null;
          "name_en": string;
          "name_te": string | null;
          "level": number;
          "is_system": boolean;
          "record_status": string;
          "created_at": string;
          "created_by": string | null;
          "updated_at": string;
          "updated_by": string | null;
          "row_version": number;
          "deleted_at": string | null;
          "mfa_required": boolean;
          "idle_timeout_minutes": number;
        };
        Insert: {
          "id"?: string;
          "key": string;
          "district_id"?: string | null;
          "name_en": string;
          "name_te"?: string | null;
          "level": number;
          "is_system"?: boolean;
          "record_status"?: string;
          "created_at"?: string;
          "created_by"?: string | null;
          "updated_at"?: string;
          "updated_by"?: string | null;
          "row_version"?: number;
          "deleted_at"?: string | null;
          "mfa_required"?: boolean;
          "idle_timeout_minutes"?: number;
        };
        Update: {
          "id"?: string;
          "key"?: string;
          "district_id"?: string | null;
          "name_en"?: string;
          "name_te"?: string | null;
          "level"?: number;
          "is_system"?: boolean;
          "record_status"?: string;
          "created_at"?: string;
          "created_by"?: string | null;
          "updated_at"?: string;
          "updated_by"?: string | null;
          "row_version"?: number;
          "deleted_at"?: string | null;
          "mfa_required"?: boolean;
          "idle_timeout_minutes"?: number;
        };
        Relationships: [
        ];
      };
      "user_assignments": {
        Row: {
          "id": string;
          "user_id": string;
          "role_id": string;
          "district_id": string | null;
          "scope_geo_unit_id": string | null;
          "module_keys": string[] | null;
          "valid_from": string;
          "valid_to": string | null;
          "assigned_by": string | null;
          "created_at": string;
          "created_by": string | null;
          "updated_at": string;
          "updated_by": string | null;
          "row_version": number;
          "deleted_at": string | null;
        };
        Insert: {
          "id"?: string;
          "user_id": string;
          "role_id": string;
          "district_id"?: string | null;
          "scope_geo_unit_id"?: string | null;
          "module_keys"?: string[] | null;
          "valid_from"?: string;
          "valid_to"?: string | null;
          "assigned_by"?: string | null;
          "created_at"?: string;
          "created_by"?: string | null;
          "updated_at"?: string;
          "updated_by"?: string | null;
          "row_version"?: number;
          "deleted_at"?: string | null;
        };
        Update: {
          "id"?: string;
          "user_id"?: string;
          "role_id"?: string;
          "district_id"?: string | null;
          "scope_geo_unit_id"?: string | null;
          "module_keys"?: string[] | null;
          "valid_from"?: string;
          "valid_to"?: string | null;
          "assigned_by"?: string | null;
          "created_at"?: string;
          "created_by"?: string | null;
          "updated_at"?: string;
          "updated_by"?: string | null;
          "row_version"?: number;
          "deleted_at"?: string | null;
        };
        Relationships: [
          {
            foreignKeyName: "user_assignments_role_id_fkey";
            columns: ["role_id"];
            isOneToOne: false;
            referencedRelation: "roles";
            referencedColumns: ["id"];
          },
        ];
      };
      "user_preferences": {
        Row: {
          "user_id": string;
          "sidebar_state": string;
          "created_at": string;
          "created_by": string | null;
          "updated_at": string;
          "updated_by": string | null;
          "row_version": number;
          "deleted_at": string | null;
        };
        Insert: {
          "user_id": string;
          "sidebar_state"?: string;
          "created_at"?: string;
          "created_by"?: string | null;
          "updated_at"?: string;
          "updated_by"?: string | null;
          "row_version"?: number;
          "deleted_at"?: string | null;
        };
        Update: {
          "user_id"?: string;
          "sidebar_state"?: string;
          "created_at"?: string;
          "created_by"?: string | null;
          "updated_at"?: string;
          "updated_by"?: string | null;
          "row_version"?: number;
          "deleted_at"?: string | null;
        };
        Relationships: [
        ];
      };
    };
    Views: {
      [_ in never]: never;
    };
    Functions: {
      "role_keys_of": {
        Args: { "p_user_id": string };
        Returns: string[];
      };
    };
    Enums: {
      [_ in never]: never;
    };
    CompositeTypes: {
      [_ in never]: never;
    };
  };
  "portal": {
    Tables: {
      [_ in never]: never;
    };
    Views: {
      [_ in never]: never;
    };
    Functions: {
      "accept_invitation": {
        Args: { "p_token_hash": string; "p_user_id": string; "p_full_name"?: string };
        Returns: string;
      };
      "add_user_begin": {
        Args: { "p_district_code": string; "p_email": string; "p_full_name": string; "p_role_id": string; "p_scope_geo_unit_id": string };
        Returns: string;
      };
      "add_user_complete": {
        Args: { "p_request_id": string; "p_user_id": string; "p_full_name": string; "p_office_phone": string };
        Returns: string;
      };
      "aggregate_correct": {
        Args: { "p_district_code": string; "p_id": string; "p_row_version": number; "p_value": number; "p_target_value": number; "p_achieved_value": number; "p_as_of": string; "p_period_label": string; "p_source_note_en": string; "p_source_note_te": string };
        Returns: string;
      };
      "aggregate_create": {
        Args: { "p_district_code": string; "p_indicator_code": string; "p_programme_code": string; "p_sector_code": string; "p_value": number; "p_target_value": number; "p_achieved_value": number; "p_as_of": string; "p_period_label": string; "p_source_note_en": string; "p_source_note_te": string };
        Returns: string;
      };
      "aggregate_history": {
        Args: { "p_district_code": string; "p_id": string };
        Returns: unknown[];
      };
      "aggregate_reports": {
        Args: { "p_district_code": string; "p_scope": string; "p_id": string };
        Returns: unknown[];
      };
      "aggregate_verify": {
        Args: { "p_district_code": string; "p_id": string; "p_row_version": number };
        Returns: string;
      };
      "aggregate_withdraw": {
        Args: { "p_district_code": string; "p_id": string; "p_row_version": number; "p_reason": string };
        Returns: string;
      };
      "audit_district": {
        Args: { "p_district_code": string };
        Returns: string;
      };
      "audit_entity_types": {
        Args: Record<PropertyKey, never>;
        Returns: unknown[];
      };
      "audit_event": {
        Args: { "p_district_code": string; "p_all": boolean; "p_id": string };
        Returns: unknown[];
      };
      "audit_events": {
        Args: { "p_district_code": string; "p_all": boolean; "p_from": string; "p_to": string; "p_entity": string; "p_action": string; "p_actor": string; "p_record": string; "p_before_at": unknown; "p_before_id": string; "p_limit": number };
        Returns: unknown[];
      };
      "audit_export": {
        Args: { "p_district_code": string; "p_all": boolean; "p_from": string; "p_to": string; "p_entity": string; "p_action": string; "p_actor": string; "p_record": string };
        Returns: unknown[];
      };
      "audit_scope": {
        Args: { "p_district_code": string };
        Returns: Json;
      };
      "chc_centres": {
        Args: { "p_district_code": string; "p_id": string };
        Returns: unknown[];
      };
      "chc_equipment": {
        Args: { "p_district_code": string; "p_centre_id": string };
        Returns: unknown[];
      };
      "chc_hires": {
        Args: { "p_district_code": string; "p_centre_id": string };
        Returns: unknown[];
      };
      "chc_history": {
        Args: { "p_district_code": string; "p_centre_id": string };
        Returns: unknown[];
      };
      "chc_maintenance": {
        Args: { "p_district_code": string; "p_centre_id": string };
        Returns: unknown[];
      };
      "chc_overview": {
        Args: { "p_district_code": string };
        Returns: Json;
      };
      "chc_rates": {
        Args: { "p_district_code": string; "p_centre_id": string };
        Returns: unknown[];
      };
      "chc_remove": {
        Args: { "p_district_code": string; "p_item_type": string; "p_id": string; "p_reason": string };
        Returns: boolean;
      };
      "chc_save_centre": {
        Args: { "p_district_code": string; "p_id": string; "p_row_version": number; "p_name_en": string; "p_name_te": string; "p_geo_unit_id": string; "p_managed_by_kind": string; "p_opened_on": string; "p_committee_formed_on": string; "p_committee_size": number; "p_committee_note": string; "p_status": string; "p_notes": string; "p_managed_by_institution_id"?: string };
        Returns: string[];
      };
      "chc_save_equipment": {
        Args: { "p_district_code": string; "p_id": string; "p_row_version": number; "p_centre_id": string; "p_equipment_type": string; "p_label": string; "p_make": string; "p_model": string; "p_specification": string; "p_registration_no": string; "p_purchase_value": number; "p_purchased_on": string; "p_condition": string; "p_is_working": boolean; "p_not_working_reason": string; "p_not_working_note": string };
        Returns: string[];
      };
      "chc_save_hire": {
        Args: { "p_district_code": string; "p_id": string; "p_row_version": number; "p_centre_id": string; "p_equipment_id": string; "p_hire_date": string; "p_quantity": number; "p_charge_unit": string; "p_rate": number; "p_charges": number; "p_amount_received": number; "p_requester_name": string; "p_requester_village_id": string; "p_status": string; "p_notes": string };
        Returns: string[];
      };
      "chc_save_maintenance": {
        Args: { "p_district_code": string; "p_id": string; "p_row_version": number; "p_centre_id": string; "p_equipment_id": string; "p_kind": string; "p_started_on": string; "p_completed_on": string; "p_downtime_days": number; "p_cost": number; "p_description": string; "p_done_by": string };
        Returns: string[];
      };
      "chc_save_rate": {
        Args: { "p_district_code": string; "p_id": string; "p_row_version": number; "p_centre_id": string; "p_equipment_type": string; "p_charge_unit": string; "p_rate": number; "p_market_rate": number; "p_effective_from": string; "p_effective_to": string; "p_approved_note": string };
        Returns: string[];
      };
      "chc_verify": {
        Args: { "p_district_code": string; "p_item_type": string; "p_id": string };
        Returns: string;
      };
      "create_invitation": {
        Args: { "p_district_code": string; "p_email": string; "p_full_name": string; "p_role_id": string; "p_scope_geo_unit_id": string; "p_token_hash": string };
        Returns: unknown[];
      };
      "dashboard_design_add_widget": {
        Args: { "p_district_code": string; "p_version_id": string; "p_kind": string; "p_size": string; "p_indicator_code": string; "p_of_indicator_code": string; "p_sub_indicator_codes": Json; "p_programme_code": string; "p_settings": Json; "p_title_en": string; "p_title_te": string; "p_body_en": string; "p_body_te": string };
        Returns: string;
      };
      "dashboard_design_catalogue": {
        Args: Record<PropertyKey, never>;
        Returns: unknown[];
      };
      "dashboard_design_create_variant": {
        Args: { "p_district_code": string; "p_dashboard_key": string };
        Returns: string;
      };
      "dashboard_design_discard": {
        Args: { "p_district_code": string; "p_version_id": string; "p_row_version": number };
        Returns: unknown;
      };
      "dashboard_design_layout": {
        Args: { "p_district_code": string; "p_layout_id": string };
        Returns: Json;
      };
      "dashboard_design_move_widget": {
        Args: { "p_district_code": string; "p_widget_id": string; "p_direction": string };
        Returns: number;
      };
      "dashboard_design_overview": {
        Args: { "p_district_code": string };
        Returns: unknown[];
      };
      "dashboard_design_preview": {
        Args: { "p_district_code": string; "p_version_id": string };
        Returns: Json;
      };
      "dashboard_design_publish": {
        Args: { "p_district_code": string; "p_version_id": string; "p_row_version": number; "p_change_note": string };
        Returns: number;
      };
      "dashboard_design_remove_widget": {
        Args: { "p_district_code": string; "p_widget_id": string };
        Returns: unknown;
      };
      "dashboard_design_restore": {
        Args: { "p_district_code": string; "p_version_id": string };
        Returns: number;
      };
      "dashboard_design_start_draft": {
        Args: { "p_district_code": string; "p_layout_id": string };
        Returns: string;
      };
      "dashboard_design_update_widget": {
        Args: { "p_district_code": string; "p_widget_id": string; "p_row_version": number; "p_size": string; "p_indicator_code": string; "p_of_indicator_code": string; "p_sub_indicator_codes": Json; "p_programme_code": string; "p_settings": Json; "p_title_en": string; "p_title_te": string; "p_body_en": string; "p_body_te": string };
        Returns: number;
      };
      "dashboard_design_widgets": {
        Args: { "p_district_code": string; "p_version_id": string };
        Returns: unknown[];
      };
      "dashboard_home": {
        Args: { "p_district_code": string };
        Returns: Json;
      };
      "dashboard_indicators": {
        Args: Record<PropertyKey, never>;
        Returns: unknown[];
      };
      "dashboard_page": {
        Args: { "p_district_code": string; "p_template": string };
        Returns: Json;
      };
      "dashboard_programmes": {
        Args: Record<PropertyKey, never>;
        Returns: unknown[];
      };
      "dashboard_values": {
        Args: { "p_district_code": string };
        Returns: unknown[];
      };
      "delegation_options": {
        Args: Record<PropertyKey, never>;
        Returns: unknown[];
      };
      "delegation_overview": {
        Args: { "p_district_code": string };
        Returns: unknown[];
      };
      "delegation_remove": {
        Args: { "p_district_code": string; "p_id": string; "p_row_version": number; "p_reason": string };
        Returns: boolean;
      };
      "delegation_save": {
        Args: { "p_district_code": string; "p_id": string; "p_row_version": number; "p_capability": string; "p_role_id": string; "p_scope": string; "p_effect": string; "p_reason": string };
        Returns: string;
      };
      "demo_status": {
        Args: { "p_district_code": string };
        Returns: boolean;
      };
      "designation_confirm": {
        Args: { "p_code": string; "p_role_key": string; "p_row_version": number };
        Returns: number;
      };
      "designation_role_options": {
        Args: Record<PropertyKey, never>;
        Returns: unknown[];
      };
      "designations_list": {
        Args: Record<PropertyKey, never>;
        Returns: unknown[];
      };
      "district_geo": {
        Args: { "p_district_code": string; "p_parent_id"?: string };
        Returns: unknown[];
      };
      "district_invitations": {
        Args: { "p_district_code": string };
        Returns: unknown[];
      };
      "district_module_set": {
        Args: { "p_district_code": string; "p_module_key": string; "p_status": string; "p_row_version": number; "p_confirm": string };
        Returns: number;
      };
      "district_modules": {
        Args: { "p_district_code": string };
        Returns: unknown[];
      };
      "district_staff": {
        Args: { "p_district_code": string };
        Returns: unknown[];
      };
      "district_user": {
        Args: { "p_district_code": string; "p_user_id": string };
        Returns: unknown[];
      };
      "district_user_controls": {
        Args: { "p_district_code": string };
        Returns: unknown[];
      };
      "exchange_batches": {
        Args: { "p_district_code": string; "p_id": string };
        Returns: unknown[];
      };
      "exchange_commit": {
        Args: { "p_district_code": string; "p_batch_id": string };
        Returns: Json;
      };
      "exchange_decide": {
        Args: { "p_district_code": string; "p_batch_id": string; "p_row_id": string; "p_decision": string };
        Returns: number;
      };
      "exchange_discard": {
        Args: { "p_district_code": string; "p_batch_id": string };
        Returns: string;
      };
      "exchange_map": {
        Args: { "p_district_code": string; "p_batch_id": string; "p_mapping": string };
        Returns: Json;
      };
      "exchange_overview": {
        Args: { "p_district_code": string };
        Returns: Json;
      };
      "exchange_rollback": {
        Args: { "p_district_code": string; "p_batch_id": string; "p_reason": string };
        Returns: Json;
      };
      "exchange_rows": {
        Args: { "p_district_code": string; "p_batch_id": string; "p_action": string; "p_limit": number; "p_offset": number };
        Returns: unknown[];
      };
      "exchange_sources": {
        Args: Record<PropertyKey, never>;
        Returns: unknown[];
      };
      "exchange_templates": {
        Args: { "p_district_code": string };
        Returns: unknown[];
      };
      "exchange_upload": {
        Args: { "p_district_code": string; "p_template_code": string; "p_external_system": string; "p_file_name": string; "p_file_kind": string; "p_file_sha256": string; "p_file_bytes": number; "p_sheet_name": string; "p_headers": string; "p_rows": string };
        Returns: string;
      };
      "feature_enabled": {
        Args: { "p_district_code": string; "p_key": string };
        Returns: boolean;
      };
      "field_add_evidence": {
        Args: { "p_district_code": string; "p_visit_id": string; "p_report_id": string; "p_mime_type": string; "p_bytes": number; "p_sha256": string; "p_caption": string; "p_captured_at": unknown; "p_location_consent": boolean; "p_location_precision": string; "p_latitude": number; "p_longitude": number; "p_accuracy_m": number; "p_client_uuid": string };
        Returns: unknown[];
      };
      "field_confirm_evidence": {
        Args: { "p_district_code": string; "p_id": string };
        Returns: unknown;
      };
      "field_evidence": {
        Args: { "p_district_code": string; "p_visit_id": string; "p_report_id": string; "p_id": string };
        Returns: unknown[];
      };
      "field_forms": {
        Args: { "p_district_code": string };
        Returns: unknown[];
      };
      "field_link_candidates": {
        Args: { "p_district_code": string; "p_report_id": string };
        Returns: unknown[];
      };
      "field_overview": {
        Args: { "p_district_code": string };
        Returns: Json;
      };
      "field_report": {
        Args: { "p_district_code": string; "p_id": string };
        Returns: Json;
      };
      "field_reports": {
        Args: { "p_district_code": string; "p_id": string; "p_scope": string };
        Returns: unknown[];
      };
      "field_review_report": {
        Args: { "p_district_code": string; "p_id": string; "p_decision": string; "p_note": string };
        Returns: string;
      };
      "field_save_report": {
        Args: { "p_district_code": string; "p_id": string; "p_row_version": number; "p_form_version_id": string; "p_geo_unit_id": string; "p_subject_type": string; "p_subject_id": string; "p_period_start": string; "p_period_end": string; "p_answers": Json; "p_submit": boolean; "p_task_id": string; "p_visit_id": string; "p_source": string; "p_client_uuid": string };
        Returns: unknown[];
      };
      "field_save_visit": {
        Args: { "p_district_code": string; "p_id": string; "p_row_version": number; "p_geo_unit_id": string; "p_subject_type": string; "p_subject_id": string; "p_visited_on": string; "p_purpose": string; "p_notes": string; "p_location_consent": boolean; "p_location_precision": string; "p_latitude": number; "p_longitude": number; "p_accuracy_m": number; "p_task_id": string; "p_source": string; "p_client_uuid": string };
        Returns: unknown[];
      };
      "field_set_links": {
        Args: { "p_district_code": string; "p_report_id": string; "p_linked": Json };
        Returns: number;
      };
      "field_subject_options": {
        Args: { "p_district_code": string; "p_subject_type": string; "p_search": string };
        Returns: unknown[];
      };
      "field_visits": {
        Args: { "p_district_code": string; "p_id": string };
        Returns: unknown[];
      };
      "fieldapp_capabilities": {
        Args: { "p_district_code": string; "p_functions": Json };
        Returns: Json;
      };
      "fieldapp_device_log": {
        Args: { "p_district_code": string; "p_device_id": string; "p_limit": number };
        Returns: unknown[];
      };
      "fieldapp_log_sync": {
        Args: { "p_district_code": string; "p_device_id": string; "p_app_version": string; "p_entries": Json };
        Returns: number;
      };
      "fieldapp_settings": {
        Args: { "p_district_code": string };
        Returns: Json;
      };
      "fieldapp_sync_monitor": {
        Args: { "p_district_code": string };
        Returns: unknown[];
      };
      "form_check": {
        Args: { "p_district_code": string; "p_definition": Json; "p_answers": Json; "p_complete": boolean };
        Returns: Json;
      };
      "form_discard_draft": {
        Args: { "p_district_code": string; "p_version_id": string; "p_row_version": number };
        Returns: unknown;
      };
      "form_get": {
        Args: { "p_district_code": string; "p_key": string };
        Returns: Json;
      };
      "form_list": {
        Args: { "p_district_code": string };
        Returns: unknown[];
      };
      "form_new_version": {
        Args: { "p_district_code": string; "p_key": string; "p_change_note": string };
        Returns: string;
      };
      "form_options": {
        Args: { "p_district_code": string };
        Returns: Json;
      };
      "form_publish": {
        Args: { "p_district_code": string; "p_version_id": string; "p_row_version": number; "p_confirm_removed": boolean };
        Returns: Json;
      };
      "form_require_manage": {
        Args: { "p_form_key": string };
        Returns: unknown;
      };
      "form_retire": {
        Args: { "p_district_code": string; "p_version_id": string; "p_row_version": number };
        Returns: number;
      };
      "form_row": {
        Args: { "p_district_id": string; "p_key": string };
        Returns: unknown;
      };
      "form_save": {
        Args: { "p_district_code": string; "p_key": string; "p_row_version": number; "p_scope": string; "p_name": string; "p_purpose": string; "p_title_en": string; "p_title_te": string; "p_description_en": string; "p_description_te": string; "p_read_permission": string; "p_submit_permission": string; "p_definition": Json };
        Returns: string;
      };
      "form_save_draft": {
        Args: { "p_district_code": string; "p_version_id": string; "p_row_version": number; "p_definition": Json; "p_change_note": string };
        Returns: number;
      };
      "form_set_active": {
        Args: { "p_district_code": string; "p_key": string; "p_row_version": number; "p_active": boolean };
        Returns: number;
      };
      "form_version_row": {
        Args: { "p_district_id": string; "p_version_id": string };
        Returns: unknown;
      };
      "geo_unit": {
        Args: { "p_district_code": string; "p_id": string };
        Returns: unknown[];
      };
      "ifc_achievements": {
        Args: { "p_district_code": string; "p_cluster_id": string };
        Returns: unknown[];
      };
      "ifc_add_area": {
        Args: { "p_district_code": string; "p_cluster_id": string; "p_area_unit_id": string };
        Returns: string;
      };
      "ifc_areas": {
        Args: { "p_district_code": string; "p_cluster_id": string };
        Returns: unknown[];
      };
      "ifc_clusters": {
        Args: { "p_district_code": string; "p_id": string };
        Returns: unknown[];
      };
      "ifc_history": {
        Args: { "p_district_code": string; "p_cluster_id": string };
        Returns: unknown[];
      };
      "ifc_lsc": {
        Args: { "p_district_code": string; "p_cluster_id": string };
        Returns: unknown[];
      };
      "ifc_lsc_services": {
        Args: { "p_district_code": string; "p_cluster_id": string };
        Returns: unknown[];
      };
      "ifc_overview": {
        Args: { "p_district_code": string; "p_quarter_start": string };
        Returns: Json;
      };
      "ifc_plan": {
        Args: { "p_district_code": string; "p_cluster_id": string; "p_from": string; "p_to": string };
        Returns: unknown[];
      };
      "ifc_remove": {
        Args: { "p_district_code": string; "p_item_type": string; "p_id": string; "p_reason": string };
        Returns: boolean;
      };
      "ifc_save_achievement": {
        Args: { "p_district_code": string; "p_id": string; "p_row_version": number; "p_plan_line_id": string; "p_achieved_on": string; "p_value": number; "p_source_note": string; "p_notes": string };
        Returns: string[];
      };
      "ifc_save_cluster": {
        Args: { "p_district_code": string; "p_id": string; "p_row_version": number; "p_cluster_code": string; "p_name_en": string; "p_name_te": string; "p_phase": string; "p_geo_unit_id": string; "p_target_households": number; "p_covered_households": number; "p_covered_as_of": string; "p_covered_source": string; "p_notes": string; "p_linked_fpo_institution_id"?: string };
        Returns: string[];
      };
      "ifc_save_lsc": {
        Args: { "p_district_code": string; "p_id": string; "p_row_version": number; "p_cluster_id": string; "p_name_en": string; "p_name_te": string; "p_status": string; "p_services": string; "p_location_unit_id": string; "p_location_note": string; "p_opened_on": string };
        Returns: string[];
      };
      "ifc_save_lsc_service": {
        Args: { "p_district_code": string; "p_id": string; "p_row_version": number; "p_lsc_id": string; "p_service": string; "p_served_on": string; "p_households_served": number; "p_value_inr": number; "p_description": string };
        Returns: string[];
      };
      "ifc_save_plan_line": {
        Args: { "p_district_code": string; "p_id": string; "p_row_version": number; "p_cluster_id": string; "p_activity_en": string; "p_activity_te": string; "p_category": string; "p_funding_source": string; "p_period_month": string; "p_target_value": number; "p_target_unit": string };
        Returns: string[];
      };
      "ifc_verify": {
        Args: { "p_district_code": string; "p_item_type": string; "p_id": string };
        Returns: string;
      };
      "inst_get": {
        Args: { "p_district_code": string; "p_id": string };
        Returns: Json;
      };
      "inst_history": {
        Args: { "p_district_code": string; "p_id": string };
        Returns: unknown[];
      };
      "inst_link_options": {
        Args: { "p_district_code": string; "p_link_role": string; "p_search": string; "p_limit": number };
        Returns: unknown[];
      };
      "inst_links": {
        Args: { "p_district_code": string; "p_id": string };
        Returns: unknown[];
      };
      "inst_list": {
        Args: { "p_district_code": string; "p_type_code": string; "p_mandal_id": string; "p_status": string; "p_completeness": string; "p_trust": string; "p_search": string; "p_limit": number; "p_offset": number };
        Returns: unknown[];
      };
      "inst_overview": {
        Args: { "p_district_code": string };
        Returns: Json;
      };
      "inst_parent_options": {
        Args: { "p_district_code": string; "p_type_code": string; "p_geo_unit_id": string; "p_search": string };
        Returns: unknown[];
      };
      "inst_registrations": {
        Args: { "p_district_code": string; "p_id": string };
        Returns: unknown[];
      };
      "inst_save": {
        Args: { "p_district_code": string; "p_id": string; "p_row_version": number; "p_type_code": string; "p_geo_unit_id": string; "p_official_code": string; "p_name_en": string; "p_name_te": string; "p_formed_on": string; "p_status": string; "p_parent_id": string; "p_details": string };
        Returns: unknown[];
      };
      "inst_save_registration": {
        Args: { "p_district_code": string; "p_institution_id": string; "p_id": string; "p_row_version": number; "p_registration_type": string; "p_authority": string; "p_number": string; "p_registered_on": string; "p_valid_until": string; "p_compliance_status": string; "p_note": string; "p_remove": boolean };
        Returns: string;
      };
      "inst_types": {
        Args: Record<PropertyKey, never>;
        Returns: unknown[];
      };
      "inst_verify": {
        Args: { "p_district_code": string; "p_item": string; "p_id": string; "p_action": string };
        Returns: string;
      };
      "invitation_preview": {
        Args: { "p_token_hash": string };
        Returns: unknown[];
      };
      "invite_roles": {
        Args: { "p_district_code": string };
        Returns: unknown[];
      };
      "maintenance_status": {
        Args: { "p_district_code": string };
        Returns: unknown[];
      };
      "mkt_add_match": {
        Args: { "p_district_code": string; "p_enquiry_id": string; "p_institution_id": string; "p_lot_id": string; "p_qty_t": number; "p_note": string };
        Returns: string[];
      };
      "mkt_add_producer": {
        Args: { "p_district_code": string; "p_lot_id": string; "p_institution_id": string; "p_share_t": number; "p_note": string };
        Returns: string[];
      };
      "mkt_buyers": {
        Args: { "p_district_code": string; "p_id": string };
        Returns: unknown[];
      };
      "mkt_check_buyer": {
        Args: { "p_district_code": string; "p_id": string; "p_note": string };
        Returns: boolean;
      };
      "mkt_commodities": {
        Args: { "p_include_inactive": boolean };
        Returns: unknown[];
      };
      "mkt_enquiries": {
        Args: { "p_district_code": string; "p_id": string };
        Returns: unknown[];
      };
      "mkt_history": {
        Args: { "p_district_code": string; "p_kind": string; "p_id": string };
        Returns: unknown[];
      };
      "mkt_introduce": {
        Args: { "p_district_code": string; "p_enquiry_id": string; "p_note": string };
        Returns: string;
      };
      "mkt_lot_preview": {
        Args: { "p_district_code": string; "p_id": string };
        Returns: Json;
      };
      "mkt_lot_producers": {
        Args: { "p_district_code": string; "p_lot_id": string };
        Returns: unknown[];
      };
      "mkt_lot_step": {
        Args: { "p_district_code": string; "p_id": string; "p_step": string; "p_note": string };
        Returns: string;
      };
      "mkt_lots": {
        Args: { "p_district_code": string; "p_id": string };
        Returns: unknown[];
      };
      "mkt_matches": {
        Args: { "p_district_code": string; "p_enquiry_id": string };
        Returns: unknown[];
      };
      "mkt_overview": {
        Args: { "p_district_code": string };
        Returns: Json;
      };
      "mkt_remove_lot": {
        Args: { "p_district_code": string; "p_id": string; "p_reason": string };
        Returns: boolean;
      };
      "mkt_remove_match": {
        Args: { "p_district_code": string; "p_id": string; "p_reason": string };
        Returns: boolean;
      };
      "mkt_remove_producer": {
        Args: { "p_district_code": string; "p_id": string; "p_reason": string };
        Returns: boolean;
      };
      "mkt_reveal_contact": {
        Args: { "p_district_code": string; "p_kind": string; "p_id": string };
        Returns: Json;
      };
      "mkt_save_buyer": {
        Args: { "p_district_code": string; "p_id": string; "p_row_version": number; "p_name": string; "p_buyer_type": string; "p_place": string; "p_contact_phone": string; "p_contact_email": string; "p_website": string; "p_notes": string; "p_active": boolean };
        Returns: string[];
      };
      "mkt_save_commodity": {
        Args: { "p_id": string; "p_row_version": number; "p_code": string; "p_kind": string; "p_name_en": string; "p_name_te": string; "p_source_note": string; "p_sort_order": number; "p_active": boolean };
        Returns: string[];
      };
      "mkt_save_enquiry": {
        Args: { "p_district_code": string; "p_id": string; "p_row_version": number; "p_lot_id": string; "p_commodity_id": string; "p_buyer_id": string; "p_organisation": string; "p_buyer_type": string; "p_contact_name": string; "p_contact_phone": string; "p_contact_email": string; "p_channel": string; "p_received_on": string; "p_quantity_t": number; "p_delivery_place": string; "p_preferred_from": string; "p_preferred_to": string; "p_quality_requirements": string; "p_consent": boolean; "p_notes": string };
        Returns: string[];
      };
      "mkt_save_lot": {
        Args: { "p_district_code": string; "p_id": string; "p_row_version": number; "p_kind": string; "p_commodity_id": string; "p_geo_unit_id": string; "p_variety": string; "p_stage": string; "p_qty_low_t": number; "p_qty_high_t": number; "p_qty_t": number; "p_qty_per": string; "p_capacity_text": string; "p_months": Json; "p_season_year": number; "p_grade": string; "p_certifications": Json; "p_packing": string; "p_link_page": string; "p_notes": string };
        Returns: string[];
      };
      "mkt_set_stage": {
        Args: { "p_district_code": string; "p_enquiry_id": string; "p_stage": string; "p_note": string };
        Returns: string;
      };
      "module_states": {
        Args: { "p_district_code": string };
        Returns: unknown[];
      };
      "my_context": {
        Args: Record<PropertyKey, never>;
        Returns: Json;
      };
      "password_changed": {
        Args: { "p_user_id": string };
        Returns: boolean;
      };
      "platform_district": {
        Args: { "p_district_code": string };
        Returns: Json;
      };
      "platform_district_module_counts": {
        Args: { "p_district_id": string };
        Returns: unknown[];
      };
      "platform_district_save": {
        Args: { "p_district_code": string; "p_row_version": number; "p_name_en": string; "p_name_te": string; "p_default_locale": string; "p_branding": string; "p_contact": string };
        Returns: number;
      };
      "platform_district_status": {
        Args: { "p_district_code": string; "p_row_version": number; "p_status": string; "p_reason": string; "p_confirm": string };
        Returns: number;
      };
      "platform_districts": {
        Args: Record<PropertyKey, never>;
        Returns: unknown[];
      };
      "platform_domain_save": {
        Args: { "p_district_code": string; "p_hostname": string; "p_row_version": number; "p_is_primary": boolean; "p_status": string };
        Returns: number;
      };
      "platform_flag_reset": {
        Args: { "p_district_code": string; "p_key": string; "p_reason": string; "p_row_version": number };
        Returns: boolean;
      };
      "platform_flag_set": {
        Args: { "p_district_code": string; "p_key": string; "p_scope": string; "p_enabled": boolean; "p_reason": string; "p_row_version": number };
        Returns: number;
      };
      "platform_flags": {
        Args: { "p_district_code": string };
        Returns: unknown[];
      };
      "platform_maintenance": {
        Args: Record<PropertyKey, never>;
        Returns: unknown[];
      };
      "platform_maintenance_clear": {
        Args: { "p_district_code": string };
        Returns: boolean;
      };
      "platform_maintenance_set": {
        Args: { "p_district_code": string; "p_scope": string; "p_mode": string; "p_message_en": string; "p_message_te": string };
        Returns: boolean;
      };
      "platform_modules": {
        Args: Record<PropertyKey, never>;
        Returns: unknown[];
      };
      "platform_onboard": {
        Args: { "p_district_code": string; "p_name_te": string; "p_default_locale": string; "p_modules": string };
        Returns: number;
      };
      "platform_onboard_options": {
        Args: Record<PropertyKey, never>;
        Returns: unknown[];
      };
      "platform_overview": {
        Args: Record<PropertyKey, never>;
        Returns: Json;
      };
      "platform_require": {
        Args: { "p_permission": string };
        Returns: unknown;
      };
      "product_categories": {
        Args: { "p_district_code": string };
        Returns: unknown[];
      };
      "product_counts": {
        Args: { "p_district_code": string };
        Returns: unknown[];
      };
      "product_delete": {
        Args: { "p_district_code": string; "p_id": string; "p_reason": string };
        Returns: boolean;
      };
      "product_history": {
        Args: { "p_district_code": string; "p_id": string };
        Returns: unknown[];
      };
      "product_queue": {
        Args: { "p_district_code": string };
        Returns: unknown[];
      };
      "product_save": {
        Args: { "p_district_code": string; "p_id": string; "p_row_version": number; "p_slug": string; "p_category": string; "p_name_en": string; "p_name_te": string; "p_te_working": boolean; "p_description_en": string; "p_description_te": string; "p_unit_en": string; "p_unit_te": string; "p_price_inr": number; "p_min_order_en": string; "p_min_order_te": string; "p_availability_en": string; "p_availability_te": string; "p_producer_type": string; "p_producer_institution_id": string; "p_consent_recorded_on": string; "p_note_en": string; "p_note_te": string; "p_sort_order": number; "p_submit": boolean };
        Returns: unknown[];
      };
      "product_transition": {
        Args: { "p_district_code": string; "p_id": string; "p_action": string; "p_note": string };
        Returns: string;
      };
      "products": {
        Args: { "p_district_code": string; "p_id": string };
        Returns: unknown[];
      };
      "proj_add_link": {
        Args: { "p_district_code": string; "p_project_id": string; "p_unit_id": string; "p_object_type": string; "p_object_id": string; "p_role": string; "p_members_covered": number; "p_note": string };
        Returns: string[];
      };
      "proj_assignments": {
        Args: { "p_district_code": string; "p_project_id": string };
        Returns: unknown[];
      };
      "proj_end_link": {
        Args: { "p_district_code": string; "p_id": string };
        Returns: boolean;
      };
      "proj_events": {
        Args: { "p_district_code": string; "p_project_id": string; "p_unit_id": string };
        Returns: unknown[];
      };
      "proj_legs": {
        Args: { "p_district_code": string; "p_project_id": string };
        Returns: unknown[];
      };
      "proj_links": {
        Args: { "p_district_code": string; "p_project_id": string; "p_unit_id": string };
        Returns: unknown[];
      };
      "proj_milestones": {
        Args: { "p_district_code": string; "p_project_id": string; "p_unit_id": string };
        Returns: unknown[];
      };
      "proj_overview": {
        Args: { "p_district_code": string };
        Returns: Json;
      };
      "proj_pipeline": {
        Args: { "p_district_code": string; "p_type_code": string; "p_mandal_id": string };
        Returns: Json;
      };
      "proj_projects": {
        Args: { "p_district_code": string; "p_id": string };
        Returns: unknown[];
      };
      "proj_record_event": {
        Args: { "p_district_code": string; "p_project_id": string; "p_unit_id": string; "p_leg_id": string; "p_kind": string; "p_to_stage": string; "p_occurred_on": string; "p_note": string; "p_reason_code": string; "p_quantities": Json; "p_to_leg_id": string; "p_client_uuid": string };
        Returns: unknown[];
      };
      "proj_review_event": {
        Args: { "p_district_code": string; "p_id": string; "p_decision": string; "p_note": string };
        Returns: string;
      };
      "proj_review_queue": {
        Args: { "p_district_code": string };
        Returns: unknown[];
      };
      "proj_save_assignment": {
        Args: { "p_district_code": string; "p_id": string; "p_row_version": number; "p_project_id": string; "p_leg_id": string; "p_unit_id": string; "p_assignee_user_id": string; "p_role": string; "p_valid_from": string; "p_valid_to": string; "p_note": string };
        Returns: string[];
      };
      "proj_save_project": {
        Args: { "p_district_code": string; "p_id": string; "p_row_version": number; "p_project_type_id": string; "p_programme_id": string; "p_name_en": string; "p_name_te": string; "p_geo_unit_id": string; "p_description": string; "p_source_reference": string; "p_sanctioned_on": string; "p_start_date": string; "p_sanctioned_amount": number; "p_details": Json; "p_owner_user_id": string };
        Returns: string[];
      };
      "proj_save_unit": {
        Args: { "p_district_code": string; "p_id": string; "p_row_version": number; "p_project_id": string; "p_unit_kind": string; "p_label": string; "p_geo_unit_id": string; "p_sector_code": string; "p_activity_en": string; "p_activity_te": string; "p_is_new_enterprise": boolean; "p_investment_amount": number; "p_credit_amount": number; "p_credit_programme_id": string; "p_start_date": string; "p_shg_institution_id": string };
        Returns: string[];
      };
      "proj_set_delay_reason": {
        Args: { "p_district_code": string; "p_milestone_id": string; "p_reason_code": string; "p_note": string };
        Returns: boolean;
      };
      "proj_types": {
        Args: { "p_district_code": string };
        Returns: unknown[];
      };
      "proj_units": {
        Args: { "p_district_code": string; "p_project_id": string; "p_id": string; "p_type_code": string };
        Returns: unknown[];
      };
      "proj_vocab": {
        Args: Record<PropertyKey, never>;
        Returns: Json;
      };
      "recycle_counts": {
        Args: { "p_district_code": string };
        Returns: unknown[];
      };
      "recycle_items": {
        Args: { "p_district_code": string; "p_table": string; "p_before_at": unknown; "p_before_id": string; "p_limit": number };
        Returns: unknown[];
      };
      "recycle_purge": {
        Args: { "p_district_code": string; "p_table": string; "p_id": string; "p_confirm": string };
        Returns: string;
      };
      "recycle_restore": {
        Args: { "p_district_code": string; "p_table": string; "p_id": string; "p_reason": string };
        Returns: string;
      };
      "recycle_scope": {
        Args: { "p_district_code": string };
        Returns: Json;
      };
      "recycle_tables": {
        Args: Record<PropertyKey, never>;
        Returns: unknown[];
      };
      "reset_user_password": {
        Args: { "p_district_code": string; "p_user_id": string };
        Returns: boolean;
      };
      "revoke_invitation": {
        Args: { "p_invitation_id": string };
        Returns: boolean;
      };
      "scheme_achievement": {
        Args: { "p_district_code": string; "p_programme_code": string; "p_financial_year": string; "p_quarter": number };
        Returns: unknown[];
      };
      "scheme_catalogue": {
        Args: { "p_district_code": string; "p_programme_code": string };
        Returns: unknown[];
      };
      "scheme_catalogue_save": {
        Args: { "p_programme_code": string; "p_row_version": number; "p_category_code": string; "p_name_en": string; "p_name_te": string; "p_full_name_en": string; "p_name_confirmed": boolean; "p_sector_code": string; "p_beneficiary_type": string; "p_funding_source_en": string; "p_eligibility_summary_en": string; "p_eligibility_summary_te": string; "p_facts_source_en": string; "p_measure_indicator_code": string };
        Returns: string;
      };
      "scheme_overview": {
        Args: { "p_district_code": string };
        Returns: Json;
      };
      "scheme_set_district": {
        Args: { "p_district_code": string; "p_programme_code": string; "p_status": string; "p_local_name_en": string; "p_local_name_te": string; "p_note_en": string; "p_row_version": number };
        Returns: string;
      };
      "scheme_targets": {
        Args: { "p_district_code": string; "p_programme_code": string; "p_financial_year": string; "p_id": string };
        Returns: unknown[];
      };
      "set_my_locale": {
        Args: { "p_locale": string };
        Returns: unknown;
      };
      "set_my_preferences": {
        Args: { "p_sidebar_state": string };
        Returns: unknown;
      };
      "set_user_status": {
        Args: { "p_district_code": string; "p_user_id": string; "p_status": string };
        Returns: boolean;
      };
      "settings_district": {
        Args: { "p_district_code": string };
        Returns: string;
      };
      "settings_history": {
        Args: { "p_district_code": string; "p_key": string };
        Returns: unknown[];
      };
      "settings_list": {
        Args: { "p_district_code": string };
        Returns: unknown[];
      };
      "settings_reset": {
        Args: { "p_district_code": string; "p_key": string; "p_row_version": number };
        Returns: boolean;
      };
      "settings_save": {
        Args: { "p_district_code": string; "p_key": string; "p_scope": string; "p_value": string; "p_row_version": number };
        Returns: number;
      };
      "target_save": {
        Args: { "p_district_code": string; "p_programme_code": string; "p_geo_unit_id": string; "p_financial_year": string; "p_quarter": number; "p_target_value": number; "p_source_note_en": string; "p_source_note_te": string; "p_id": string; "p_row_version": number };
        Returns: string;
      };
      "target_verify": {
        Args: { "p_district_code": string; "p_id": string; "p_row_version": number };
        Returns: string;
      };
      "website_figures": {
        Args: { "p_district_code": string };
        Returns: unknown[];
      };
      "website_history": {
        Args: { "p_district_code": string; "p_item_type": string; "p_id": string };
        Returns: unknown[];
      };
      "website_offices": {
        Args: { "p_district_code": string; "p_id": string };
        Returns: unknown[];
      };
      "website_overview": {
        Args: { "p_district_code": string };
        Returns: Json;
      };
      "website_pages": {
        Args: { "p_district_code": string; "p_id": string };
        Returns: unknown[];
      };
      "website_people": {
        Args: { "p_district_code": string; "p_id": string };
        Returns: unknown[];
      };
      "website_posts": {
        Args: { "p_district_code": string; "p_id": string };
        Returns: unknown[];
      };
      "website_publish_figure": {
        Args: { "p_district_code": string; "p_indicator_code": string; "p_value": number; "p_unit": string; "p_as_of": string; "p_period_label": string; "p_source_note_en": string; "p_source_note_te": string };
        Returns: string;
      };
      "website_queue": {
        Args: { "p_district_code": string };
        Returns: unknown[];
      };
      "website_save_office": {
        Args: { "p_district_code": string; "p_id": string; "p_row_version": number; "p_kind": string; "p_geo_unit_id": string; "p_name_en": string; "p_name_te": string; "p_address_en": string; "p_address_te": string; "p_phone": string; "p_email": string; "p_hours_en": string; "p_hours_te": string; "p_services_en": string; "p_services_te": string; "p_sort_order": number; "p_submit": boolean };
        Returns: unknown[];
      };
      "website_save_page": {
        Args: { "p_district_code": string; "p_id": string; "p_row_version": number; "p_kind": string; "p_slug": string; "p_category": string; "p_sort_order": number; "p_title_en": string; "p_summary_en": string; "p_body_en": string; "p_title_te": string; "p_summary_te": string; "p_body_te": string; "p_submit": boolean };
        Returns: unknown[];
      };
      "website_save_person": {
        Args: { "p_district_code": string; "p_id": string; "p_row_version": number; "p_kind": string; "p_designation_en": string; "p_designation_te": string; "p_name_en": string; "p_name_te": string; "p_organisation_en": string; "p_organisation_te": string; "p_office_phone": string; "p_sort_order": number; "p_submit": boolean };
        Returns: unknown[];
      };
      "website_save_post": {
        Args: { "p_district_code": string; "p_id": string; "p_row_version": number; "p_kind": string; "p_geo_unit_id": string; "p_title_en": string; "p_title_te": string; "p_summary_en": string; "p_summary_te": string; "p_body_en": string; "p_body_te": string; "p_issued_on": string; "p_last_date": string; "p_event_starts_at": unknown; "p_event_ends_at": unknown; "p_place_en": string; "p_place_te": string; "p_reference_no": string; "p_consent_recorded_on": string; "p_submit": boolean };
        Returns: unknown[];
      };
      "website_save_setting": {
        Args: { "p_district_code": string; "p_key": string; "p_value": string };
        Returns: boolean;
      };
      "website_save_site_name": {
        Args: { "p_district_code": string; "p_name_te": string };
        Returns: boolean;
      };
      "website_transition": {
        Args: { "p_district_code": string; "p_item_type": string; "p_id": string; "p_action": string; "p_note": string };
        Returns: string;
      };
      "website_withdraw_figure": {
        Args: { "p_district_code": string; "p_id": string; "p_reason": string };
        Returns: boolean;
      };
      "work_acknowledge": {
        Args: { "p_district_code": string; "p_escalation_id": string; "p_note": string };
        Returns: string;
      };
      "work_add_watcher": {
        Args: { "p_district_code": string; "p_task_id": string; "p_user_id": string; "p_note": string };
        Returns: string;
      };
      "work_assign": {
        Args: { "p_district_code": string; "p_id": string; "p_row_version": number; "p_owner_user_id": string };
        Returns: string;
      };
      "work_escalate": {
        Args: { "p_district_code": string; "p_task_id": string; "p_note": string };
        Returns: string;
      };
      "work_inbox": {
        Args: { "p_district_code": string };
        Returns: unknown[];
      };
      "work_mark_done": {
        Args: { "p_district_code": string; "p_id": string; "p_note": string; "p_client_uuid": string };
        Returns: unknown[];
      };
      "work_overview": {
        Args: { "p_district_code": string };
        Returns: Json;
      };
      "work_permission_options": {
        Args: { "p_district_code": string };
        Returns: unknown[];
      };
      "work_remind": {
        Args: { "p_district_code": string; "p_task_id": string; "p_note": string };
        Returns: string;
      };
      "work_reminder_rules": {
        Args: { "p_district_code": string };
        Returns: Json;
      };
      "work_remove_watcher": {
        Args: { "p_district_code": string; "p_id": string };
        Returns: string;
      };
      "work_run_due": {
        Args: { "p_now": unknown };
        Returns: Json;
      };
      "work_save_reminder_rule": {
        Args: { "p_district_code": string; "p_row_version": number; "p_before_days": string; "p_overdue_daily": string; "p_holiday_shift": string; "p_channels": string; "p_note": string };
        Returns: string;
      };
      "work_save_task": {
        Args: { "p_district_code": string; "p_id": string; "p_row_version": number; "p_title_en": string; "p_title_te": string; "p_description": string; "p_due_on": string; "p_priority": string; "p_geo_unit_id": string; "p_project_id": string; "p_owner_user_id": string };
        Returns: string[];
      };
      "work_save_template": {
        Args: { "p_district_code": string; "p_id": string; "p_row_version": number; "p_code": string; "p_title_en": string; "p_title_te": string; "p_description_en": string; "p_description_te": string; "p_freq": string; "p_day": number; "p_weekday": number; "p_on": string; "p_lead_days": number; "p_owner_kind": string; "p_owner_permission": string; "p_form_key": string; "p_priority": string; "p_reminder_before_days": string; "p_geo_unit_id": string; "p_valid_from": string; "p_valid_to": string; "p_note_en": string };
        Returns: string[];
      };
      "work_set_status": {
        Args: { "p_district_code": string; "p_id": string; "p_row_version": number; "p_status": string; "p_note": string; "p_blocked_reason": string };
        Returns: string;
      };
      "work_set_template_enabled": {
        Args: { "p_district_code": string; "p_id": string; "p_enabled": boolean };
        Returns: string;
      };
      "work_task_history": {
        Args: { "p_district_code": string; "p_task_id": string };
        Returns: unknown[];
      };
      "work_tasks": {
        Args: { "p_district_code": string; "p_scope": string; "p_id": string };
        Returns: unknown[];
      };
      "work_template_preview": {
        Args: { "p_district_code": string; "p_id": string; "p_count": number };
        Returns: unknown[];
      };
      "work_templates": {
        Args: { "p_district_code": string; "p_id": string };
        Returns: unknown[];
      };
      "work_watchers": {
        Args: { "p_district_code": string; "p_task_id": string };
        Returns: unknown[];
      };
    };
    Enums: {
      [_ in never]: never;
    };
    CompositeTypes: {
      [_ in never]: never;
    };
  };
  "public_site": {
    Tables: {
      [_ in never]: never;
    };
    Views: {
      [_ in never]: never;
    };
    Functions: {
      "buyer_lot": {
        Args: { "p_code": string; "p_lot_code": string };
        Returns: unknown[];
      };
      "buyer_lots": {
        Args: { "p_code": string };
        Returns: unknown[];
      };
      "documents": {
        Args: { "p_code": string };
        Returns: unknown[];
      };
      "figures": {
        Args: { "p_code": string };
        Returns: unknown[];
      };
      "mandals": {
        Args: { "p_code": string };
        Returns: unknown[];
      };
      "media": {
        Args: { "p_code": string; "p_usage": string };
        Returns: unknown[];
      };
      "offices": {
        Args: { "p_code": string };
        Returns: unknown[];
      };
      "page": {
        Args: { "p_code": string; "p_kind": string; "p_slug": string };
        Returns: unknown[];
      };
      "pages": {
        Args: { "p_code": string; "p_kind": string };
        Returns: unknown[];
      };
      "people": {
        Args: { "p_code": string };
        Returns: unknown[];
      };
      "posts": {
        Args: { "p_code": string; "p_kind": string };
        Returns: unknown[];
      };
      "product": {
        Args: { "p_code": string; "p_slug": string };
        Returns: unknown[];
      };
      "product_categories": {
        Args: { "p_code": string };
        Returns: unknown[];
      };
      "products": {
        Args: { "p_code": string };
        Returns: unknown[];
      };
      "resolve_host": {
        Args: { "p_hostname": string };
        Returns: string[];
      };
      "site": {
        Args: { "p_code": string };
        Returns: Json;
      };
      "sites": {
        Args: Record<PropertyKey, never>;
        Returns: unknown[];
      };
    };
    Enums: {
      [_ in never]: never;
    };
    CompositeTypes: {
      [_ in never]: never;
    };
  };
};

type PublicSchemaName = Exclude<keyof Database, "public" | "graphql_public">;

/** Row type of a table: Tables<"geo", "geo_units">. */
export type Tables<S extends PublicSchemaName, T extends keyof Database[S]["Tables"]> =
  Database[S]["Tables"][T] extends { Row: infer R } ? R : never;
export type TablesInsert<S extends PublicSchemaName, T extends keyof Database[S]["Tables"]> =
  Database[S]["Tables"][T] extends { Insert: infer I } ? I : never;
export type TablesUpdate<S extends PublicSchemaName, T extends keyof Database[S]["Tables"]> =
  Database[S]["Tables"][T] extends { Update: infer U } ? U : never;
export type Enums<S extends PublicSchemaName, E extends keyof Database[S]["Enums"]> = Database[S]["Enums"][E];
