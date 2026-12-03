# Project: Pleroma ActivityPub validation
# File: idna_host_validation.ex
# Purpose: Preserve the compatibility entrypoint for IDNA-aware origin checks.
# Responsibilities: Delegate authority comparisons to the shared origin policy.
# This file intentionally does not contain changeset error policy or URI fetching.

defmodule Pleroma.Web.ActivityPub.ObjectValidators.IDNAHostValidation do
  @moduledoc """
  Compares complete ActivityPub origins, including IDNA-equivalent DNS names.

  ActivityPub identifiers can spell the same DNS name with Unicode labels or
  their ASCII punycode form. Scheme, port and URI validity remain part of the
  same authority check; host equivalence alone cannot grant authority.
  """

  def same_domain?(changeset, fields) when is_list(fields) do
    Pleroma.Web.ActivityPub.ObjectValidators.CommonValidations.same_domain?(changeset, fields)
  end
end

# end of idna_host_validation.ex
