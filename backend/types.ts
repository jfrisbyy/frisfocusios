/* eslint-disable */
// AUTO-GENERATED — DO NOT EDIT
// Run migrations to regenerate.

export type Json =
  | string
  | number
  | boolean
  | null
  | { [key: string]: Json | undefined }
  | Json[]

export type Database = {
  // Allows to automatically instantiate createClient with right options
  // instead of createClient<Database, { PostgrestVersion: 'XX' }>(URL, KEY)
  __InternalSupabase: {
    PostgrestVersion: "14.5"
  }
  public: {
    Tables: {
      ai_usage: {
        Row: {
          created_at: string
          fn: string
          id: number
          user_id: string
        }
        Insert: {
          created_at?: string
          fn: string
          id?: number
          user_id: string
        }
        Update: {
          created_at?: string
          fn?: string
          id?: number
          user_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "ai_usage_user_id_fkey"
            columns: ["user_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      blocks: {
        Row: {
          blocked_id: string
          blocker_id: string
          created_at: string
          id: string
        }
        Insert: {
          blocked_id: string
          blocker_id: string
          created_at?: string
          id?: string
        }
        Update: {
          blocked_id?: string
          blocker_id?: string
          created_at?: string
          id?: string
        }
        Relationships: [
          {
            foreignKeyName: "blocks_blocked_id_fkey"
            columns: ["blocked_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "blocks_blocker_id_fkey"
            columns: ["blocker_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      cadence_outcome_events: {
        Row: {
          account_id: string
          client_event_id: string | null
          consumed_by_frisfocus: boolean
          created_at: string
          event_type: string
          id: string
          metrics: Json
          occurred_at: string
          routine_id: string | null
          source_app: string
          verified: boolean
        }
        Insert: {
          account_id: string
          client_event_id?: string | null
          consumed_by_frisfocus?: boolean
          created_at?: string
          event_type: string
          id?: string
          metrics?: Json
          occurred_at?: string
          routine_id?: string | null
          source_app?: string
          verified?: boolean
        }
        Update: {
          account_id?: string
          client_event_id?: string | null
          consumed_by_frisfocus?: boolean
          created_at?: string
          event_type?: string
          id?: string
          metrics?: Json
          occurred_at?: string
          routine_id?: string | null
          source_app?: string
          verified?: boolean
        }
        Relationships: [
          {
            foreignKeyName: "cadence_outcome_events_account_id_fkey"
            columns: ["account_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "cadence_outcome_events_routine_id_fkey"
            columns: ["routine_id"]
            isOneToOne: false
            referencedRelation: "cadence_routines"
            referencedColumns: ["id"]
          },
        ]
      }
      cadence_routines: {
        Row: {
          account_id: string
          created_at: string
          est_minutes: number
          id: string
          kind: string | null
          name: string
          step_count: number
          updated_at: string
        }
        Insert: {
          account_id: string
          created_at?: string
          est_minutes?: number
          id?: string
          kind?: string | null
          name: string
          step_count?: number
          updated_at?: string
        }
        Update: {
          account_id?: string
          created_at?: string
          est_minutes?: number
          id?: string
          kind?: string | null
          name?: string
          step_count?: number
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "cadence_routines_account_id_fkey"
            columns: ["account_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      cheers: {
        Row: {
          created_at: string
          dismissed_at: string | null
          id: string
          message: string
          reaction: string | null
          reaction_at: string | null
          read_at: string | null
          recipient_id: string
          sender_id: string
        }
        Insert: {
          created_at?: string
          dismissed_at?: string | null
          id?: string
          message: string
          reaction?: string | null
          reaction_at?: string | null
          read_at?: string | null
          recipient_id: string
          sender_id: string
        }
        Update: {
          created_at?: string
          dismissed_at?: string | null
          id?: string
          message?: string
          reaction?: string | null
          reaction_at?: string | null
          read_at?: string | null
          recipient_id?: string
          sender_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "cheers_recipient_id_fkey"
            columns: ["recipient_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "cheers_sender_id_fkey"
            columns: ["sender_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      circle_chapters: {
        Row: {
          actor_id: string | null
          circle_id: string
          created_at: string
          detail: string | null
          ended_at: string | null
          id: string
          layers: string[]
          outcome: string
          started_at: string
          title: string
        }
        Insert: {
          actor_id?: string | null
          circle_id: string
          created_at?: string
          detail?: string | null
          ended_at?: string | null
          id?: string
          layers?: string[]
          outcome?: string
          started_at?: string
          title: string
        }
        Update: {
          actor_id?: string | null
          circle_id?: string
          created_at?: string
          detail?: string | null
          ended_at?: string | null
          id?: string
          layers?: string[]
          outcome?: string
          started_at?: string
          title?: string
        }
        Relationships: [
          {
            foreignKeyName: "circle_chapters_actor_id_fkey"
            columns: ["actor_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "circle_chapters_circle_id_fkey"
            columns: ["circle_id"]
            isOneToOne: false
            referencedRelation: "circles"
            referencedColumns: ["id"]
          },
        ]
      }
      circle_contributions: {
        Row: {
          amount: number
          circle_id: string
          created_at: string
          id: string
          note: string | null
          user_id: string
        }
        Insert: {
          amount: number
          circle_id: string
          created_at?: string
          id?: string
          note?: string | null
          user_id: string
        }
        Update: {
          amount?: number
          circle_id?: string
          created_at?: string
          id?: string
          note?: string | null
          user_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "circle_contributions_circle_id_fkey"
            columns: ["circle_id"]
            isOneToOne: false
            referencedRelation: "circles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "circle_contributions_user_id_fkey"
            columns: ["user_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      circle_event_checkins: {
        Row: {
          at: string
          event_id: string
          id: string
          user_id: string
        }
        Insert: {
          at?: string
          event_id: string
          id: string
          user_id: string
        }
        Update: {
          at?: string
          event_id?: string
          id?: string
          user_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "circle_event_checkins_event_id_fkey"
            columns: ["event_id"]
            isOneToOne: false
            referencedRelation: "circle_events"
            referencedColumns: ["id"]
          },
        ]
      }
      circle_event_rsvps: {
        Row: {
          event_id: string
          id: string
          status: string
          updated_at: string
          user_id: string
        }
        Insert: {
          event_id: string
          id?: string
          status: string
          updated_at?: string
          user_id: string
        }
        Update: {
          event_id?: string
          id?: string
          status?: string
          updated_at?: string
          user_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "circle_event_rsvps_event_id_fkey"
            columns: ["event_id"]
            isOneToOne: false
            referencedRelation: "circle_events"
            referencedColumns: ["id"]
          },
        ]
      }
      circle_events: {
        Row: {
          circle_id: string
          created_at: string
          creator_id: string
          details: string | null
          end_at: string | null
          id: string
          linked_circle_task_id: string | null
          location: string | null
          reminder_minutes: number
          repeat_end_count: number | null
          repeat_end_date: string | null
          repeat_frequency: string
          repeat_weekdays: number[]
          series_id: string
          start_at: string
          title: string
        }
        Insert: {
          circle_id: string
          created_at?: string
          creator_id: string
          details?: string | null
          end_at?: string | null
          id: string
          linked_circle_task_id?: string | null
          location?: string | null
          reminder_minutes?: number
          repeat_end_count?: number | null
          repeat_end_date?: string | null
          repeat_frequency?: string
          repeat_weekdays?: number[]
          series_id: string
          start_at: string
          title: string
        }
        Update: {
          circle_id?: string
          created_at?: string
          creator_id?: string
          details?: string | null
          end_at?: string | null
          id?: string
          linked_circle_task_id?: string | null
          location?: string | null
          reminder_minutes?: number
          repeat_end_count?: number | null
          repeat_end_date?: string | null
          repeat_frequency?: string
          repeat_weekdays?: number[]
          series_id?: string
          start_at?: string
          title?: string
        }
        Relationships: [
          {
            foreignKeyName: "circle_events_circle_id_fkey"
            columns: ["circle_id"]
            isOneToOne: false
            referencedRelation: "circles"
            referencedColumns: ["id"]
          },
        ]
      }
      circle_invitations: {
        Row: {
          circle_id: string
          created_at: string
          id: string
          invitee_id: string
          inviter_id: string
          responded_at: string | null
          status: string
        }
        Insert: {
          circle_id: string
          created_at?: string
          id?: string
          invitee_id: string
          inviter_id: string
          responded_at?: string | null
          status?: string
        }
        Update: {
          circle_id?: string
          created_at?: string
          id?: string
          invitee_id?: string
          inviter_id?: string
          responded_at?: string | null
          status?: string
        }
        Relationships: [
          {
            foreignKeyName: "circle_invitations_circle_id_fkey"
            columns: ["circle_id"]
            isOneToOne: false
            referencedRelation: "circles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "circle_invitations_invitee_id_fkey"
            columns: ["invitee_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "circle_invitations_inviter_id_fkey"
            columns: ["inviter_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      circle_join_requests: {
        Row: {
          circle_id: string
          created_at: string
          id: string
          requester_id: string
          responded_at: string | null
          status: string
        }
        Insert: {
          circle_id: string
          created_at?: string
          id?: string
          requester_id: string
          responded_at?: string | null
          status?: string
        }
        Update: {
          circle_id?: string
          created_at?: string
          id?: string
          requester_id?: string
          responded_at?: string | null
          status?: string
        }
        Relationships: [
          {
            foreignKeyName: "circle_join_requests_circle_id_fkey"
            columns: ["circle_id"]
            isOneToOne: false
            referencedRelation: "circles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "circle_join_requests_requester_id_fkey"
            columns: ["requester_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      circle_members: {
        Row: {
          circle_id: string
          id: string
          joined_at: string
          role: string
          user_id: string
        }
        Insert: {
          circle_id: string
          id?: string
          joined_at?: string
          role?: string
          user_id: string
        }
        Update: {
          circle_id?: string
          id?: string
          joined_at?: string
          role?: string
          user_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "circle_members_circle_id_fkey"
            columns: ["circle_id"]
            isOneToOne: false
            referencedRelation: "circles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "circle_members_user_id_fkey"
            columns: ["user_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      circle_task_completions: {
        Row: {
          circle_id: string
          completed_on: string
          created_at: string
          id: string
          task_id: string
          user_id: string
        }
        Insert: {
          circle_id: string
          completed_on?: string
          created_at?: string
          id?: string
          task_id: string
          user_id: string
        }
        Update: {
          circle_id?: string
          completed_on?: string
          created_at?: string
          id?: string
          task_id?: string
          user_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "circle_task_completions_circle_id_fkey"
            columns: ["circle_id"]
            isOneToOne: false
            referencedRelation: "circles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "circle_task_completions_task_id_fkey"
            columns: ["task_id"]
            isOneToOne: false
            referencedRelation: "circle_tasks"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "circle_task_completions_user_id_fkey"
            columns: ["user_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      circle_task_requests: {
        Row: {
          circle_id: string
          created_at: string
          id: string
          requester_id: string
          responded_at: string | null
          status: string
          title: string
        }
        Insert: {
          circle_id: string
          created_at?: string
          id?: string
          requester_id: string
          responded_at?: string | null
          status?: string
          title: string
        }
        Update: {
          circle_id?: string
          created_at?: string
          id?: string
          requester_id?: string
          responded_at?: string | null
          status?: string
          title?: string
        }
        Relationships: [
          {
            foreignKeyName: "circle_task_requests_circle_id_fkey"
            columns: ["circle_id"]
            isOneToOne: false
            referencedRelation: "circles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "circle_task_requests_requester_id_fkey"
            columns: ["requester_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      circle_tasks: {
        Row: {
          circle_id: string
          created_at: string
          id: string
          point_value: number | null
          position: number
          title: string
        }
        Insert: {
          circle_id: string
          created_at?: string
          id?: string
          point_value?: number | null
          position?: number
          title: string
        }
        Update: {
          circle_id?: string
          created_at?: string
          id?: string
          point_value?: number | null
          position?: number
          title?: string
        }
        Relationships: [
          {
            foreignKeyName: "circle_tasks_circle_id_fkey"
            columns: ["circle_id"]
            isOneToOne: false
            referencedRelation: "circles"
            referencedColumns: ["id"]
          },
        ]
      }
      circles: {
        Row: {
          collective_target: number | null
          collective_unit: string | null
          created_at: string
          description: string | null
          end_date: string | null
          header_url: string | null
          id: string
          join_rule: string
          members_can_propose: boolean
          name: string
          owner_id: string
          timeframe_kind: string
          type: string
          visibility: string
        }
        Insert: {
          collective_target?: number | null
          collective_unit?: string | null
          created_at?: string
          description?: string | null
          end_date?: string | null
          header_url?: string | null
          id?: string
          join_rule?: string
          members_can_propose?: boolean
          name: string
          owner_id: string
          timeframe_kind?: string
          type?: string
          visibility?: string
        }
        Update: {
          collective_target?: number | null
          collective_unit?: string | null
          created_at?: string
          description?: string | null
          end_date?: string | null
          header_url?: string | null
          id?: string
          join_rule?: string
          members_can_propose?: boolean
          name?: string
          owner_id?: string
          timeframe_kind?: string
          type?: string
          visibility?: string
        }
        Relationships: [
          {
            foreignKeyName: "circles_owner_id_fkey"
            columns: ["owner_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      contact_keys: {
        Row: {
          phone: string | null
          phone_hash: string | null
          updated_at: string
          user_id: string
        }
        Insert: {
          phone?: string | null
          phone_hash?: string | null
          updated_at?: string
          user_id?: string
        }
        Update: {
          phone?: string | null
          phone_hash?: string | null
          updated_at?: string
          user_id?: string
        }
        Relationships: []
      }
      device_tokens: {
        Row: {
          created_at: string
          platform: string
          token: string
          updated_at: string
          user_id: string
        }
        Insert: {
          created_at?: string
          platform?: string
          token: string
          updated_at?: string
          user_id: string
        }
        Update: {
          created_at?: string
          platform?: string
          token?: string
          updated_at?: string
          user_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "device_tokens_user_id_fkey"
            columns: ["user_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      diagnostics_events: {
        Row: {
          app_version: string | null
          created_at: string
          detail: Json | null
          id: string
          install_id: string
          kind: string
          name: string
          occurred_at: string
          os_version: string | null
        }
        Insert: {
          app_version?: string | null
          created_at?: string
          detail?: Json | null
          id?: string
          install_id: string
          kind: string
          name: string
          occurred_at: string
          os_version?: string | null
        }
        Update: {
          app_version?: string | null
          created_at?: string
          detail?: Json | null
          id?: string
          install_id?: string
          kind?: string
          name?: string
          occurred_at?: string
          os_version?: string | null
        }
        Relationships: []
      }
      direct_messages: {
        Row: {
          body: string | null
          created_at: string
          id: string
          kind: string
          media_duration: number | null
          media_kind: string | null
          media_path: string | null
          read_at: string | null
          recipient_id: string
          sender_id: string
          story_post_id: string | null
          watched_at: string | null
        }
        Insert: {
          body?: string | null
          created_at?: string
          id?: string
          kind?: string
          media_duration?: number | null
          media_kind?: string | null
          media_path?: string | null
          read_at?: string | null
          recipient_id: string
          sender_id: string
          story_post_id?: string | null
          watched_at?: string | null
        }
        Update: {
          body?: string | null
          created_at?: string
          id?: string
          kind?: string
          media_duration?: number | null
          media_kind?: string | null
          media_path?: string | null
          read_at?: string | null
          recipient_id?: string
          sender_id?: string
          story_post_id?: string | null
          watched_at?: string | null
        }
        Relationships: [
          {
            foreignKeyName: "direct_messages_recipient_id_fkey"
            columns: ["recipient_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "direct_messages_sender_id_fkey"
            columns: ["sender_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "direct_messages_story_post_id_fkey"
            columns: ["story_post_id"]
            isOneToOne: false
            referencedRelation: "story_posts"
            referencedColumns: ["id"]
          },
        ]
      }
      esengo_entitlements: {
        Row: {
          account_id: string
          created_at: string
          id: string
          product: string
          renews_at: string | null
          source: string | null
          status: string
          updated_at: string
        }
        Insert: {
          account_id: string
          created_at?: string
          id?: string
          product: string
          renews_at?: string | null
          source?: string | null
          status?: string
          updated_at?: string
        }
        Update: {
          account_id?: string
          created_at?: string
          id?: string
          product?: string
          renews_at?: string | null
          source?: string | null
          status?: string
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "esengo_entitlements_account_id_fkey"
            columns: ["account_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      focus_blocks: {
        Row: {
          ended_at: string | null
          host_id: string
          id: string
          label: string | null
          planned_minutes: number
          started_at: string
        }
        Insert: {
          ended_at?: string | null
          host_id: string
          id?: string
          label?: string | null
          planned_minutes?: number
          started_at?: string
        }
        Update: {
          ended_at?: string | null
          host_id?: string
          id?: string
          label?: string | null
          planned_minutes?: number
          started_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "focus_blocks_host_id_fkey"
            columns: ["host_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      focus_participants: {
        Row: {
          block_id: string
          id: string
          leaf_tier: string
          state: string
          updated_at: string
          user_id: string
        }
        Insert: {
          block_id: string
          id?: string
          leaf_tier?: string
          state?: string
          updated_at?: string
          user_id: string
        }
        Update: {
          block_id?: string
          id?: string
          leaf_tier?: string
          state?: string
          updated_at?: string
          user_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "focus_participants_block_id_fkey"
            columns: ["block_id"]
            isOneToOne: false
            referencedRelation: "focus_blocks"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "focus_participants_user_id_fkey"
            columns: ["user_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      focus_shared_tasks: {
        Row: {
          block_id: string
          created_at: string
          done: boolean
          id: string
          task_id: string
          title: string
          user_id: string
        }
        Insert: {
          block_id: string
          created_at?: string
          done?: boolean
          id?: string
          task_id: string
          title: string
          user_id: string
        }
        Update: {
          block_id?: string
          created_at?: string
          done?: boolean
          id?: string
          task_id?: string
          title?: string
          user_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "focus_shared_tasks_block_id_fkey"
            columns: ["block_id"]
            isOneToOne: false
            referencedRelation: "focus_blocks"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "focus_shared_tasks_user_id_fkey"
            columns: ["user_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      friend_requests: {
        Row: {
          addressee_id: string
          created_at: string
          id: string
          requester_id: string
          responded_at: string | null
          status: string
        }
        Insert: {
          addressee_id: string
          created_at?: string
          id?: string
          requester_id: string
          responded_at?: string | null
          status?: string
        }
        Update: {
          addressee_id?: string
          created_at?: string
          id?: string
          requester_id?: string
          responded_at?: string | null
          status?: string
        }
        Relationships: [
          {
            foreignKeyName: "friend_requests_addressee_id_fkey"
            columns: ["addressee_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "friend_requests_requester_id_fkey"
            columns: ["requester_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      friendships: {
        Row: {
          created_at: string
          id: string
          user_a: string
          user_b: string
        }
        Insert: {
          created_at?: string
          id?: string
          user_a: string
          user_b: string
        }
        Update: {
          created_at?: string
          id?: string
          user_a?: string
          user_b?: string
        }
        Relationships: [
          {
            foreignKeyName: "friendships_user_a_fkey"
            columns: ["user_a"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "friendships_user_b_fkey"
            columns: ["user_b"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      golden_hour_picks: {
        Row: {
          circle_id: string
          created_at: string
          day: string
          fire_minute: number
          id: string
          picker_id: string
        }
        Insert: {
          circle_id: string
          created_at?: string
          day: string
          fire_minute: number
          id?: string
          picker_id: string
        }
        Update: {
          circle_id?: string
          created_at?: string
          day?: string
          fire_minute?: number
          id?: string
          picker_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "golden_hour_picks_circle_id_fkey"
            columns: ["circle_id"]
            isOneToOne: false
            referencedRelation: "circles"
            referencedColumns: ["id"]
          },
        ]
      }
      golden_hour_posts: {
        Row: {
          circle_id: string
          day: string
          fired_at: string
          id: string
          media_duration: number | null
          media_kind: string
          media_path: string | null
          posted_at: string
          seconds_to_spare: number | null
          user_id: string
        }
        Insert: {
          circle_id: string
          day: string
          fired_at: string
          id?: string
          media_duration?: number | null
          media_kind?: string
          media_path?: string | null
          posted_at?: string
          seconds_to_spare?: number | null
          user_id: string
        }
        Update: {
          circle_id?: string
          day?: string
          fired_at?: string
          id?: string
          media_duration?: number | null
          media_kind?: string
          media_path?: string | null
          posted_at?: string
          seconds_to_spare?: number | null
          user_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "golden_hour_posts_circle_id_fkey"
            columns: ["circle_id"]
            isOneToOne: false
            referencedRelation: "circles"
            referencedColumns: ["id"]
          },
        ]
      }
      golden_hour_settings: {
        Row: {
          circle_id: string
          enabled: boolean
          fire_minute: number
          mode: string
          time_zone: string
          updated_at: string
          updated_by: string | null
        }
        Insert: {
          circle_id: string
          enabled?: boolean
          fire_minute?: number
          mode?: string
          time_zone?: string
          updated_at?: string
          updated_by?: string | null
        }
        Update: {
          circle_id?: string
          enabled?: boolean
          fire_minute?: number
          mode?: string
          time_zone?: string
          updated_at?: string
          updated_by?: string | null
        }
        Relationships: [
          {
            foreignKeyName: "golden_hour_settings_circle_id_fkey"
            columns: ["circle_id"]
            isOneToOne: true
            referencedRelation: "circles"
            referencedColumns: ["id"]
          },
        ]
      }
      moderation_actions: {
        Row: {
          action: string
          created_at: string
          id: number
          moderator_id: string
          note: string | null
          report_id: string | null
          subject_user_id: string | null
          target_id: string | null
          target_kind: string | null
        }
        Insert: {
          action: string
          created_at?: string
          id?: number
          moderator_id: string
          note?: string | null
          report_id?: string | null
          subject_user_id?: string | null
          target_id?: string | null
          target_kind?: string | null
        }
        Update: {
          action?: string
          created_at?: string
          id?: number
          moderator_id?: string
          note?: string | null
          report_id?: string | null
          subject_user_id?: string | null
          target_id?: string | null
          target_kind?: string | null
        }
        Relationships: [
          {
            foreignKeyName: "moderation_actions_report_id_fkey"
            columns: ["report_id"]
            isOneToOne: false
            referencedRelation: "reports"
            referencedColumns: ["id"]
          },
        ]
      }
      mutes: {
        Row: {
          created_at: string
          muted_id: string
          muter_id: string
        }
        Insert: {
          created_at?: string
          muted_id: string
          muter_id: string
        }
        Update: {
          created_at?: string
          muted_id?: string
          muter_id?: string
        }
        Relationships: []
      }
      note_folders: {
        Row: {
          color_key: string
          id: string
          name: string
          updated_at: string
          user_id: string
        }
        Insert: {
          color_key?: string
          id: string
          name: string
          updated_at?: string
          user_id?: string
        }
        Update: {
          color_key?: string
          id?: string
          name?: string
          updated_at?: string
          user_id?: string
        }
        Relationships: []
      }
      notes: {
        Row: {
          body: string | null
          created_at: string
          folder_id: string | null
          id: string
          is_pinned: boolean
          label: string | null
          photos: Json
          tags: string[]
          updated_at: string
          user_id: string
          voice_memos: Json
        }
        Insert: {
          body?: string | null
          created_at?: string
          folder_id?: string | null
          id: string
          is_pinned?: boolean
          label?: string | null
          photos?: Json
          tags?: string[]
          updated_at?: string
          user_id?: string
          voice_memos?: Json
        }
        Update: {
          body?: string | null
          created_at?: string
          folder_id?: string | null
          id?: string
          is_pinned?: boolean
          label?: string | null
          photos?: Json
          tags?: string[]
          updated_at?: string
          user_id?: string
          voice_memos?: Json
        }
        Relationships: []
      }
      notification_preferences: {
        Row: {
          disabled_kinds: string[]
          updated_at: string
          user_id: string
        }
        Insert: {
          disabled_kinds?: string[]
          updated_at?: string
          user_id: string
        }
        Update: {
          disabled_kinds?: string[]
          updated_at?: string
          user_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "notification_preferences_user_id_fkey"
            columns: ["user_id"]
            isOneToOne: true
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      pact_completions: {
        Row: {
          completed_on: string
          created_at: string
          id: string
          pact_id: string
          task_id: string
          user_id: string
        }
        Insert: {
          completed_on?: string
          created_at?: string
          id?: string
          pact_id: string
          task_id: string
          user_id: string
        }
        Update: {
          completed_on?: string
          created_at?: string
          id?: string
          pact_id?: string
          task_id?: string
          user_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "pact_completions_pact_id_fkey"
            columns: ["pact_id"]
            isOneToOne: false
            referencedRelation: "pacts"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "pact_completions_user_id_fkey"
            columns: ["user_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      pact_tasks: {
        Row: {
          id: string
          pact_id: string
          position: number
          title: string
        }
        Insert: {
          id?: string
          pact_id: string
          position?: number
          title: string
        }
        Update: {
          id?: string
          pact_id?: string
          position?: number
          title?: string
        }
        Relationships: [
          {
            foreignKeyName: "pact_tasks_pact_id_fkey"
            columns: ["pact_id"]
            isOneToOne: false
            referencedRelation: "pacts"
            referencedColumns: ["id"]
          },
        ]
      }
      pacts: {
        Row: {
          created_at: string
          duration_days: number
          end_date: string | null
          id: string
          partner_id: string
          proposer_id: string
          responded_at: string | null
          start_date: string | null
          status: string
          title: string | null
        }
        Insert: {
          created_at?: string
          duration_days?: number
          end_date?: string | null
          id?: string
          partner_id: string
          proposer_id: string
          responded_at?: string | null
          start_date?: string | null
          status?: string
          title?: string | null
        }
        Update: {
          created_at?: string
          duration_days?: number
          end_date?: string | null
          id?: string
          partner_id?: string
          proposer_id?: string
          responded_at?: string | null
          start_date?: string | null
          status?: string
          title?: string | null
        }
        Relationships: [
          {
            foreignKeyName: "pacts_partner_id_fkey"
            columns: ["partner_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "pacts_proposer_id_fkey"
            columns: ["proposer_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      profiles: {
        Row: {
          age_check_passed: boolean
          area_key: string | null
          area_name: string | null
          avatar_url: string | null
          bio: string | null
          created_at: string | null
          email: string | null
          header_url: string | null
          id: string
          is_test: boolean
          name: string | null
          season_card: string | null
          updated_at: string | null
          username: string | null
        }
        Insert: {
          age_check_passed?: boolean
          area_key?: string | null
          area_name?: string | null
          avatar_url?: string | null
          bio?: string | null
          created_at?: string | null
          email?: string | null
          header_url?: string | null
          id: string
          is_test?: boolean
          name?: string | null
          season_card?: string | null
          updated_at?: string | null
          username?: string | null
        }
        Update: {
          age_check_passed?: boolean
          area_key?: string | null
          area_name?: string | null
          avatar_url?: string | null
          bio?: string | null
          created_at?: string | null
          email?: string | null
          header_url?: string | null
          id?: string
          is_test?: boolean
          name?: string | null
          season_card?: string | null
          updated_at?: string | null
          username?: string | null
        }
        Relationships: []
      }
      proof_library: {
        Row: {
          caption: string | null
          captured_at: string
          created_at: string
          duration: number | null
          id: string
          kind: string
          media_path: string | null
          milestone_id: string | null
          note_id: string | null
          shared_to: string[]
          task_id: string | null
          todo_id: string | null
          user_id: string
        }
        Insert: {
          caption?: string | null
          captured_at: string
          created_at?: string
          duration?: number | null
          id?: string
          kind: string
          media_path?: string | null
          milestone_id?: string | null
          note_id?: string | null
          shared_to?: string[]
          task_id?: string | null
          todo_id?: string | null
          user_id: string
        }
        Update: {
          caption?: string | null
          captured_at?: string
          created_at?: string
          duration?: number | null
          id?: string
          kind?: string
          media_path?: string | null
          milestone_id?: string | null
          note_id?: string | null
          shared_to?: string[]
          task_id?: string | null
          todo_id?: string | null
          user_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "proof_library_user_id_fkey"
            columns: ["user_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      reports: {
        Row: {
          circle_id: string | null
          created_at: string
          details: string | null
          golden_hour_post_id: string | null
          id: string
          message_id: string | null
          reason: string
          reported_user_id: string | null
          reporter_id: string
          reviewed_at: string | null
          reviewer_id: string | null
          reviewer_note: string | null
          status: string
          story_comment_id: string | null
          story_post_id: string | null
        }
        Insert: {
          circle_id?: string | null
          created_at?: string
          details?: string | null
          golden_hour_post_id?: string | null
          id?: string
          message_id?: string | null
          reason: string
          reported_user_id?: string | null
          reporter_id: string
          reviewed_at?: string | null
          reviewer_id?: string | null
          reviewer_note?: string | null
          status?: string
          story_comment_id?: string | null
          story_post_id?: string | null
        }
        Update: {
          circle_id?: string | null
          created_at?: string
          details?: string | null
          golden_hour_post_id?: string | null
          id?: string
          message_id?: string | null
          reason?: string
          reported_user_id?: string | null
          reporter_id?: string
          reviewed_at?: string | null
          reviewer_id?: string | null
          reviewer_note?: string | null
          status?: string
          story_comment_id?: string | null
          story_post_id?: string | null
        }
        Relationships: [
          {
            foreignKeyName: "reports_circle_id_fkey"
            columns: ["circle_id"]
            isOneToOne: false
            referencedRelation: "circles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "reports_golden_hour_post_id_fkey"
            columns: ["golden_hour_post_id"]
            isOneToOne: false
            referencedRelation: "golden_hour_posts"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "reports_message_id_fkey"
            columns: ["message_id"]
            isOneToOne: false
            referencedRelation: "direct_messages"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "reports_reported_user_id_fkey"
            columns: ["reported_user_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "reports_reporter_id_fkey"
            columns: ["reporter_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      scheduled_grove_invitees: {
        Row: {
          created_at: string
          grove_id: string
          user_id: string
        }
        Insert: {
          created_at?: string
          grove_id: string
          user_id: string
        }
        Update: {
          created_at?: string
          grove_id?: string
          user_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "scheduled_grove_invitees_grove_id_fkey"
            columns: ["grove_id"]
            isOneToOne: false
            referencedRelation: "scheduled_groves"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "scheduled_grove_invitees_user_id_fkey"
            columns: ["user_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      scheduled_groves: {
        Row: {
          created_at: string
          host_id: string
          id: string
          label: string | null
          planned_minutes: number
          recurrence: string
          start_at: string
          weekdays: number[]
        }
        Insert: {
          created_at?: string
          host_id: string
          id?: string
          label?: string | null
          planned_minutes?: number
          recurrence?: string
          start_at: string
          weekdays?: number[]
        }
        Update: {
          created_at?: string
          host_id?: string
          id?: string
          label?: string | null
          planned_minutes?: number
          recurrence?: string
          start_at?: string
          weekdays?: number[]
        }
        Relationships: [
          {
            foreignKeyName: "scheduled_groves_host_id_fkey"
            columns: ["host_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      season_cards: {
        Row: {
          card: string | null
          updated_at: string
          user_id: string
        }
        Insert: {
          card?: string | null
          updated_at?: string
          user_id: string
        }
        Update: {
          card?: string | null
          updated_at?: string
          user_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "season_cards_user_id_fkey"
            columns: ["user_id"]
            isOneToOne: true
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      season_sync: {
        Row: {
          payload: string
          slice_key: string
          updated_at: string
          user_id: string
        }
        Insert: {
          payload: string
          slice_key: string
          updated_at?: string
          user_id?: string
        }
        Update: {
          payload?: string
          slice_key?: string
          updated_at?: string
          user_id?: string
        }
        Relationships: []
      }
      share_tiers: {
        Row: {
          friend_id: string
          owner_id: string
          tier: string
          updated_at: string
        }
        Insert: {
          friend_id: string
          owner_id: string
          tier: string
          updated_at?: string
        }
        Update: {
          friend_id?: string
          owner_id?: string
          tier?: string
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "share_tiers_friend_id_fkey"
            columns: ["friend_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "share_tiers_owner_id_fkey"
            columns: ["owner_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      story_comments: {
        Row: {
          body: string
          created_at: string
          id: string
          post_id: string
          user_id: string
        }
        Insert: {
          body: string
          created_at?: string
          id?: string
          post_id: string
          user_id: string
        }
        Update: {
          body?: string
          created_at?: string
          id?: string
          post_id?: string
          user_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "story_comments_post_id_fkey"
            columns: ["post_id"]
            isOneToOne: false
            referencedRelation: "story_posts"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "story_comments_user_id_fkey"
            columns: ["user_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      story_likes: {
        Row: {
          created_at: string
          id: string
          post_id: string
          user_id: string
        }
        Insert: {
          created_at?: string
          id?: string
          post_id: string
          user_id: string
        }
        Update: {
          created_at?: string
          id?: string
          post_id?: string
          user_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "story_likes_post_id_fkey"
            columns: ["post_id"]
            isOneToOne: false
            referencedRelation: "story_posts"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "story_likes_user_id_fkey"
            columns: ["user_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      story_posts: {
        Row: {
          attached_task_id: string | null
          author_id: string
          caption: string | null
          circle_id: string | null
          created_at: string
          id: string
          media_duration: number | null
          media_kind: string | null
          media_path: string | null
          media_url: string | null
        }
        Insert: {
          attached_task_id?: string | null
          author_id: string
          caption?: string | null
          circle_id?: string | null
          created_at?: string
          id?: string
          media_duration?: number | null
          media_kind?: string | null
          media_path?: string | null
          media_url?: string | null
        }
        Update: {
          attached_task_id?: string | null
          author_id?: string
          caption?: string | null
          circle_id?: string | null
          created_at?: string
          id?: string
          media_duration?: number | null
          media_kind?: string | null
          media_path?: string | null
          media_url?: string | null
        }
        Relationships: [
          {
            foreignKeyName: "story_posts_author_id_fkey"
            columns: ["author_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "story_posts_circle_id_fkey"
            columns: ["circle_id"]
            isOneToOne: false
            referencedRelation: "circles"
            referencedColumns: ["id"]
          },
        ]
      }
      story_views: {
        Row: {
          created_at: string
          id: string
          post_id: string
          viewer_id: string
        }
        Insert: {
          created_at?: string
          id?: string
          post_id: string
          viewer_id: string
        }
        Update: {
          created_at?: string
          id?: string
          post_id?: string
          viewer_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "story_views_post_id_fkey"
            columns: ["post_id"]
            isOneToOne: false
            referencedRelation: "story_posts"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "story_views_viewer_id_fkey"
            columns: ["viewer_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      suspensions: {
        Row: {
          created_at: string
          reason: string | null
          user_id: string
        }
        Insert: {
          created_at?: string
          reason?: string | null
          user_id: string
        }
        Update: {
          created_at?: string
          reason?: string | null
          user_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "suspensions_user_id_fkey"
            columns: ["user_id"]
            isOneToOne: true
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      walkthrough_progress: {
        Row: {
          seen_lessons: string[]
          tour_completed: boolean
          updated_at: string
          user_id: string
        }
        Insert: {
          seen_lessons?: string[]
          tour_completed?: boolean
          updated_at?: string
          user_id: string
        }
        Update: {
          seen_lessons?: string[]
          tour_completed?: boolean
          updated_at?: string
          user_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "walkthrough_progress_user_id_fkey"
            columns: ["user_id"]
            isOneToOne: true
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
    }
    Views: {
      [_ in never]: never
    }
    Functions: {
      approve_circle_join_request: {
        Args: { p_request_id: string }
        Returns: undefined
      }
      are_friends: { Args: { other_id: string }; Returns: boolean }
      block_severs_friendship: { Args: never; Returns: unknown }
      can_see_scheduled_grove: {
        Args: { p_grove_id: string }
        Returns: boolean
      }
      can_see_story: { Args: { p_post_id: string }; Returns: boolean }
      can_see_story_media: { Args: { p_name: string }; Returns: boolean }
      circle_allows_proposals: {
        Args: { p_circle_id: string }
        Returns: boolean
      }
      circle_is_open: { Args: { p_circle_id: string }; Returns: boolean }
      circle_join_rule: { Args: { p_circle_id: string }; Returns: string }
      claim_device_token: { Args: { p_token: string }; Returns: undefined }
      discover_public_circles: {
        Args: { search?: string }
        Returns: {
          collective_target: number
          collective_unit: string
          created_at: string
          description: string
          end_date: string
          id: string
          join_rule: string
          member_count: number
          name: string
          timeframe_kind: string
          type: string
        }[]
      }
      discover_season_glimpses: {
        Args: { target_ids: string[] }
        Returns: {
          accent_hex: string
          cover_id: string
          season_length_days: number
          season_name: string
          season_start_date: string
          user_id: string
        }[]
      }
      email_hash: { Args: { p_email: string }; Returns: string }
      esengo_has_product: { Args: { p_product: string }; Returns: boolean }
      filter_not_blocked: {
        Args: { candidate_ids: string[] }
        Returns: string[]
      }
      friend_request_guard: { Args: never; Returns: unknown }
      friends_of_friends: {
        Args: never
        Returns: {
          area_key: string
          area_name: string
          avatar_url: string
          header_url: string
          id: string
          mutual_count: number
          name: string
          username: string
        }[]
      }
      get_season_cards: {
        Args: { target_ids: string[] }
        Returns: {
          card: string
          tier: string
          user_id: string
        }[]
      }
      golden_hour_fire_at: {
        Args: { p_circle_id: string; p_day: string }
        Returns: string
      }
      golden_hour_media_unblocked: {
        Args: { p_name: string }
        Returns: boolean
      }
      golden_hour_post_guard: { Args: never; Returns: unknown }
      golden_hour_surprise_minute: {
        Args: { p_circle_id: string; p_day: string }
        Returns: number
      }
      has_golden_hour_post: {
        Args: { p_circle_id: string; p_day: string }
        Returns: boolean
      }
      hosts_scheduled_grove: { Args: { p_grove_id: string }; Returns: boolean }
      in_focus_block: { Args: { p_block_id: string }; Returns: boolean }
      is_blocked: { Args: { other_id: string }; Returns: boolean }
      is_circle_member: { Args: { p_circle_id: string }; Returns: boolean }
      is_muted: { Args: { other_id: string }; Returns: boolean }
      is_pact_member: { Args: { p_pact_id: string }; Returns: boolean }
      is_suspended: { Args: { p_user_id: string }; Returns: boolean }
      match_contact_hashes: {
        Args: { p_email_hashes: string[]; p_phone_hashes: string[] }
        Returns: {
          matched_email_hash: string
          matched_phone_hash: string
          profile_id: string
        }[]
      }
      match_contact_keys: {
        Args: { p_emails: string[]; p_phone_hashes: string[] }
        Returns: {
          matched_email: string
          matched_phone_hash: string
          profile_id: string
        }[]
      }
      match_contacts: {
        Args: { p_emails: string[]; p_phone_hashes: string[] }
        Returns: string[]
      }
      mutual_friends: {
        Args: { other_id: string }
        Returns: {
          avatar_url: string
          header_url: string
          id: string
          name: string
          username: string
        }[]
      }
      my_age_check_passed: { Args: never; Returns: boolean }
      my_circle_role: { Args: { p_circle_id: string }; Returns: string }
      owns_circle: { Args: { p_circle_id: string }; Returns: boolean }
      pact_lifecycle_guard: { Args: never; Returns: unknown }
      prune_ai_usage: { Args: never; Returns: undefined }
      record_age_check_passed: { Args: never; Returns: undefined }
      run_media_sweep: { Args: { p_function: string }; Returns: undefined }
      search_people: {
        Args: { q: string }
        Returns: {
          avatar_url: string
          header_url: string
          id: string
          name: string
          username: string
        }[]
      }
      shares_circle_with: { Args: { other_id: string }; Returns: boolean }
      thread_channel_allowed: { Args: { topic: string }; Returns: boolean }
      touch_focus_participant_for_shared_tasks: {
        Args: never
        Returns: unknown
      }
      transfer_circle_ownership: {
        Args: { p_circle_id: string; p_to_user: string }
        Returns: undefined
      }
      try_jsonb: { Args: { t: string }; Returns: Json }
      user_id: { Args: never; Returns: string }
    }
    Enums: {
      [_ in never]: never
    }
    CompositeTypes: {
      [_ in never]: never
    }
  }
}

type DatabaseWithoutInternals = Omit<Database, "__InternalSupabase">

type DefaultSchema = DatabaseWithoutInternals[Extract<keyof Database, "public">]

export type Tables<
  DefaultSchemaTableNameOrOptions extends
    | keyof (DefaultSchema["Tables"] & DefaultSchema["Views"])
    | { schema: keyof DatabaseWithoutInternals },
  TableName extends DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof (DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"] &
        DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Views"])
    : never = never,
> = DefaultSchemaTableNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? (DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"] &
      DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Views"])[TableName] extends {
      Row: infer R
    }
    ? R
    : never
  : DefaultSchemaTableNameOrOptions extends keyof (DefaultSchema["Tables"] &
        DefaultSchema["Views"])
    ? (DefaultSchema["Tables"] &
        DefaultSchema["Views"])[DefaultSchemaTableNameOrOptions] extends {
        Row: infer R
      }
      ? R
      : never
    : never

export type TablesInsert<
  DefaultSchemaTableNameOrOptions extends
    | keyof DefaultSchema["Tables"]
    | { schema: keyof DatabaseWithoutInternals },
  TableName extends DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"]
    : never = never,
> = DefaultSchemaTableNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"][TableName] extends {
      Insert: infer I
    }
    ? I
    : never
  : DefaultSchemaTableNameOrOptions extends keyof DefaultSchema["Tables"]
    ? DefaultSchema["Tables"][DefaultSchemaTableNameOrOptions] extends {
        Insert: infer I
      }
      ? I
      : never
    : never

export type TablesUpdate<
  DefaultSchemaTableNameOrOptions extends
    | keyof DefaultSchema["Tables"]
    | { schema: keyof DatabaseWithoutInternals },
  TableName extends DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"]
    : never = never,
> = DefaultSchemaTableNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"][TableName] extends {
      Update: infer U
    }
    ? U
    : never
  : DefaultSchemaTableNameOrOptions extends keyof DefaultSchema["Tables"]
    ? DefaultSchema["Tables"][DefaultSchemaTableNameOrOptions] extends {
        Update: infer U
      }
      ? U
      : never
    : never

export type Enums<
  DefaultSchemaEnumNameOrOptions extends
    | keyof DefaultSchema["Enums"]
    | { schema: keyof DatabaseWithoutInternals },
  EnumName extends DefaultSchemaEnumNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaEnumNameOrOptions["schema"]]["Enums"]
    : never = never,
> = DefaultSchemaEnumNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? DatabaseWithoutInternals[DefaultSchemaEnumNameOrOptions["schema"]]["Enums"][EnumName]
  : DefaultSchemaEnumNameOrOptions extends keyof DefaultSchema["Enums"]
    ? DefaultSchema["Enums"][DefaultSchemaEnumNameOrOptions]
    : never

export type CompositeTypes<
  PublicCompositeTypeNameOrOptions extends
    | keyof DefaultSchema["CompositeTypes"]
    | { schema: keyof DatabaseWithoutInternals },
  CompositeTypeName extends PublicCompositeTypeNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[PublicCompositeTypeNameOrOptions["schema"]]["CompositeTypes"]
    : never = never,
> = PublicCompositeTypeNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? DatabaseWithoutInternals[PublicCompositeTypeNameOrOptions["schema"]]["CompositeTypes"][CompositeTypeName]
  : PublicCompositeTypeNameOrOptions extends keyof DefaultSchema["CompositeTypes"]
    ? DefaultSchema["CompositeTypes"][PublicCompositeTypeNameOrOptions]
    : never

export const Constants = {
  public: {
    Enums: {},
  },
} as const
