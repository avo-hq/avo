module Avo
  class MediaLibraryController < Avo::ApplicationController
    include Avo::PagyCompat.backend

    before_action :authorize_access!
    before_action :set_blob, only: [:show, :update, :destroy]

    def index
      @attaching = false
    end

    def show
    end

    def destroy
      unless @blob.attachments.all? { |attachment| Avo::MediaLibrary::Access.remove?(attachment) }
        flash[:error] = "You aren't allowed to delete a file attached to a record that keeps it."
        return redirect_to avo.media_library_path(@blob), status: :see_other
      end

      @blob.destroy!

      redirect_to avo.media_library_index_path
    end

    def update
      unless Avo::MediaLibrary::Access.rename?(@blob)
        flash[:error] = "You aren't allowed to change a file attached to a record you can't edit."
        return redirect_to avo.media_library_path(@blob), status: :see_other
      end

      @blob.update!(blob_params)
    end

    def attach
      @attaching = true

      render :index
    end

    private

    # A file the user may not see answers like one that does not exist.
    def set_blob
      @blob = ActiveStorage::Blob.find(params[:id])

      raise_404 unless Avo::MediaLibrary::Access.show?(@blob)
    end

    def blob_params
      params.require(:blob).permit(:filename, metadata: [:title, :alt, :description])
    end

    def authorize_access!
      raise_404 if Avo::MediaLibrary.configuration.disabled?

      # `visible` is the per-user gate for the whole feature, not just the
      # sidebar item. It reads like access control -- a block returning false
      # for a user is plainly meant to keep that user out -- so it has to be
      # enforced here, or every Media Library route stays reachable by URL to
      # anyone who can sign in to Avo.
      raise_404 unless Avo::MediaLibrary.configuration.visible?
    end
  end
end
