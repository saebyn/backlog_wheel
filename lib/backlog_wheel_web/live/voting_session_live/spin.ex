defmodule BacklogWheelWeb.VotingSessionLive.Spin do
  @moduledoc false

  alias BacklogWheel.Voting

  def start(nil), do: {:error, "Select a voting session before spinning."}

  def start(session) do
    case Voting.spin_voting_session_wheel(session) do
      {:ok, _result} -> :ok
      {:error, reason} -> {:error, error_message(reason)}
    end
  end

  defp error_message(:no_candidates), do: "Add a game with a positive weight before spinning."
  defp error_message(:session_not_ready), do: "This voting session has already ended."

  defp error_message({:twitch_reward_cleanup_failed, _session, _reason}),
    do: "Voting was frozen. Retry Twitch reward cleanup before spinning."

  defp error_message({:twitch_reconciliation_failed, _reason}),
    do: "Twitch votes could not be reconciled. Retry before spinning."

  defp error_message(_reason), do: "The spin could not be recorded. Please try again."
end
