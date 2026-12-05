# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'competitions/certificates/templates' do
  let(:competition) { create(:competition) }
  let(:user) { competition.users.first }

  before do
    view_sanitizer.gsub(/preview\?v=\h+/, 'preview?v=VERSION')
  end

  describe 'manage templates' do
    it 'uses CRUD' do
      sign_in user

      get "/#{competition.year}/#{competition.slug}/certificates/templates"
      expect(response).to match_html_fixture.with_affix('index-empty')

      get "/#{competition.year}/#{competition.slug}/certificates/templates/new"
      expect(response).to match_html_fixture.with_affix('new')

      post "/#{competition.year}/#{competition.slug}/certificates/templates",
           params: { certificates_template: { name: '' } }
      expect(response).to match_html_fixture.with_affix('new-with-error').for_status(422)

      expect do
        post "/#{competition.year}/#{competition.slug}/certificates/templates",
             params: { certificates_template: { name: 'Urkunde' } }
        follow_redirect!
        expect(response).to match_html_fixture.with_affix('show')
      end.to change(Certificates::Template, :count).by(1)

      new_id = Certificates::Template.last.id

      get "/#{competition.year}/#{competition.slug}/certificates/templates/#{new_id}/edit"
      expect(response).to match_html_fixture.with_affix('edit')

      patch "/#{competition.year}/#{competition.slug}/certificates/templates/#{new_id}",
            params: { certificates_template: { name: '' } }
      expect(response).to match_html_fixture.with_affix('edit-with-error').for_status(422)

      expect(Certificates::Template.find(new_id).image).not_to be_present

      patch "/#{competition.year}/#{competition.slug}/certificates/templates/#{new_id}",
            params: { certificates_template: { name: 'Urkunde2', image: fixture_file_upload('pixel.jpg') } }
      expect(response).to redirect_to "/#{competition.year}/#{competition.slug}/certificates/templates/#{new_id}"

      expect(Certificates::Template.find(new_id).image).to be_present

      create(:certificates_text_field, :team_name, template_id: new_id)

      expect do
        get "/#{competition.year}/#{competition.slug}/certificates/templates/#{new_id}/duplicate"
        expect(response).to have_http_status(:not_found)
      end.not_to change(Certificates::Template, :count)

      expect do
        post "/#{competition.year}/#{competition.slug}/certificates/templates/#{new_id}/duplicate"
      end.to change(Certificates::Template, :count).by(1)
      expect(flash[:info]).to eq 'Duplikat erstellt'

      dup_id = Certificates::Template.where.not(id: new_id).last.id
      expect(response).to redirect_to "/#{competition.year}/#{competition.slug}/certificates/templates/#{dup_id}"

      get "/#{competition.year}/#{competition.slug}/certificates/templates/#{new_id}/remove_file?type=image"
      expect(response).to have_http_status(:not_found)
      expect(Certificates::Template.find(new_id).image).to be_present

      delete "/#{competition.year}/#{competition.slug}/certificates/templates/#{new_id}/remove_file?type=image"
      expect(response).to redirect_to "/#{competition.year}/#{competition.slug}/certificates/templates/#{new_id}"

      expect(Certificates::Template.find(new_id).image).not_to be_present

      expect do
        delete "/#{competition.year}/#{competition.slug}/certificates/templates/#{new_id}"
      end.to change(Certificates::Template, :count).by(-1)
    end
  end

  describe 'previews' do
    let(:template) { create(:certificates_template, competition:, image: nil) }
    let!(:text_field1) { create(:certificates_text_field, :team_name, template:) }
    let!(:text_field2) { create(:certificates_text_field, :free_text, template:) }

    it 'previews pdf' do
      sign_in user

      get "/#{competition.year}/#{competition.slug}/certificates/templates/#{template.id}.pdf"
      expect(response.content_type).to eq(Mime[:pdf])
      expect(response.header['Content-Disposition']).to eq(
        'inline; filename="urkundenvorlage-einfache-vorlage.pdf"; ' \
        "filename*=UTF-8''urkundenvorlage-einfache-vorlage.pdf",
      )
      expect(response).to have_http_status(:success)
      expect(response.body.size).to be_between 24_000, 25_000
    end
  end

  context 'when no login performed' do
    it 'fails' do
      get competition_nested('certificates/templates')
      expect_access_denied

      get competition_nested('certificates/templates/new')
      expect_access_denied

      post competition_nested('certificates/templates'),
           params: { certificates_template: { name: '' } }
      expect_access_denied
    end
  end

  describe 'preview image' do
    let(:template) { create(:certificates_template, competition:) }
    let(:path) { "/#{competition.year}/#{competition.slug}/certificates/templates/#{template.id}/preview" }

    it 'renders an image with etag' do
      sign_in user

      get path
      expect(response).to have_http_status(:success)
      expect(response.media_type).to be_in(%w[image/png image/jpeg])

      get path, headers: { 'If-None-Match' => response.headers['ETag'] }
      expect(response).to have_http_status(:not_modified)

      get "/#{competition.year}/#{competition.slug}/certificates/templates/#{template.id}"
      version = Certificates::Preview.new(template.reload).version
      expect(response.body).to include(%(class="gallery-item"), %(src="#{path}?v=#{version}"))
    end

    it 'requires access' do
      get path
      expect_access_denied
    end
  end
end
