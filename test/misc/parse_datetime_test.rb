# frozen_string_literal: true

require 'test_helper'
require 'active_scaffold_config_mock'

class DateTimeModel < ActiveRecord::Base
  include ActiveScaffold::ActiveRecordPermissions::ModelUserAccess::Model

  def self.columns
    @columns ||= [ColumnMock.new('id', '', 'int(11)'), ColumnMock.new('run_at', '', 'datetime'), ColumnMock.new('run_on', '', 'date')]
  end

  def self.columns_hash
    @columns_hash ||= columns.index_by(&:name)
  end

  def self.load_schema!
    columns_hash.each do |name, column|
      define_attribute(
        name,
        Rails.version >= '8.1' ? column.send(:cast_type) : connection.lookup_cast_type_from_column(column),
        default: column.default
      )
    end
  end
end

class ParseDatetimeTest < ActiveSupport::TestCase
  include ActiveScaffoldConfigMock
  include ActiveScaffold::AttributeParams
  include ActiveScaffold::Finder

  def setup
    ActiveScaffold::Bridges::DatePicker.install
    DateTimeModel.load_schema!
    spanish = {
      time: {
        formats: {picker: '%a, %d %b %Y %H:%M:%S'}
      },
      date: {
        day_names: %w[Domingo Lunes Martes Miércoles Jueves Viernes Sábado],
        abbr_day_names: %w[Dom Lun Mar Mié Jue Vie Sáb],
        month_names: [nil, 'Enero', 'Febrero', 'Marzo', 'Abril', 'Mayo', 'Junio', 'Julio', 'Agosto', 'Septiembre', 'Octubre', 'Noviembre', 'Diciembre'],
        abbr_month_names: [nil, 'Ene', 'Feb', 'Mar', 'Abr', 'May', 'Jun', 'Jul', 'Ago', 'Sep', 'Oct', 'Nov', 'Dic'],
        formats: {default: '%Y-%m-%d', long: '%d de %B de %Y'}
      }
    }
    I18n.backend.store_translations :es, spanish

    @config = config_for('date_time_model')
  end

  def test_trend_rejects_unsupported_units_without_dispatching_them
    Integer.any_instance.expects(:exit!).never
    Integer.any_instance.expects(:sleep).never
    column = @config.columns[:run_at]
    units = ['exit!', 'sleep', 'send', 'to_s', '', nil, ['DAYS']]
    %w[PAST FUTURE].each do |direction|
      units.each do |unit|
        assert_nil self.class.condition_for_column(column, {'opt' => direction, 'number' => '1', 'unit' => unit}, :full, {})
      end
    end
  end

  def test_date_column_ignores_unsupported_range_and_trend_unit
    column = @config.columns[:run_on]
    [
      {'opt' => 'RANGE', 'range' => 'last_week'},
      {'opt' => 'PAST', 'number' => '10', 'unit' => 'fortnights'},
      {'opt' => 'FUTURE', 'number' => '10', 'unit' => 'fortnights'}
    ].each do |value|
      assert_nil self.class.condition_for_column(column, value, :full, {})
    end
  end

  def test_trend_supports_date_and_time_units
    now = Time.zone.local(2026, 11, 23, 12)
    self.class.stubs(:datetime_now).returns(now)
    column = @config.columns[:run_at]
    directions = %w[PAST FUTURE]

    (ActiveScaffold::Finder::DATE_UNITS + ActiveScaffold::Finder::TIME_UNITS).each do |unit|
      duration = 2.public_send(unit.downcase)
      directions.each do |direction|
        expected = direction == 'PAST' ? [now.ago(duration), now] : [now, now.in(duration)]
        assert_equal expected, self.class.datetime_from_to_for_trend(column, {'opt' => direction, 'number' => '2', 'unit' => unit})
      end
    end
  end

  def test_trend_preserves_singular_and_lowercase_units
    column = @config.columns[:run_at]
    value = {'opt' => 'PAST', 'number' => '1'}
    self.class.stubs(:datetime_now).returns(Time.zone.local(2026, 11, 23, 12))

    assert_equal self.class.datetime_from_to_for_trend(column, value.merge('unit' => 'DAYS')),
                 self.class.datetime_from_to_for_trend(column, value.merge('unit' => 'day'))
  end

  def test_trend_unit_validation_can_be_extended
    finder = Class.new do
      include ActiveScaffoldConfigMock
      include ActiveScaffold::Finder

      def self.valid_datetime_trend_unit?(unit)
        super || unit == 'fortnights'
      end
    end
    now = Time.zone.local(2026, 11, 23, 12)
    finder.stubs(:datetime_now).returns(now)
    column = @config.columns[:run_at]
    value = {'number' => '2', 'unit' => 'FORTNIGHT'}

    assert_equal [nil, nil], self.class.datetime_from_to_for_trend(column, value.merge('opt' => 'PAST'))
    assert_equal [now.ago(2.fortnights), now], finder.datetime_from_to_for_trend(column, value.merge('opt' => 'PAST'))
    assert_equal [now, now.in(2.fortnights)], finder.datetime_from_to_for_trend(column, value.merge('opt' => 'FUTURE'))
    assert finder.valid_datetime_trend_unit?('days')
    assert_not finder.valid_datetime_trend_unit?('exit!')
  end

  def test_translate_to_english
    I18n.with_locale :es do
      assert_equal 'Mon, 03 Apr 2017 16:30:26', translate_datetime('Lun, 03 Abr 2017 16:30:26')
      assert_equal 'Fri, 24 Mar 2017 16:30:26', translate_datetime('Vie, 24 Mar 2017 16:30:26')
      assert_equal 'Tue, 28 Mar 2017 16:30:26', translate_datetime('Mar, 28 Mar 2017 16:30:26')
    end
  end

  def test_translate_to_english_with_different_order
    I18n.with_locale :es do
      format = '%d %b %Y, %a, %H:%M:%S'
      assert_equal '03 Apr 2017, Mon, 16:30:26', translate_datetime('03 Abr 2017, Lun, 16:30:26', format)
      assert_equal '24 Mar 2017, Fri, 16:30:26', translate_datetime('24 Mar 2017, Vie, 16:30:26', format)
      assert_equal '28 Mar 2017, Tue, 16:30:26', translate_datetime('28 Mar 2017, Mar, 16:30:26', format)
    end
  end

  def test_translate_to_english_with_words
    I18n.with_locale :es do
      format = '%A, %d de %B %Y, %H:%M:%S'
      assert_equal 'Monday, 03 de April de 2017, 16:30:26', translate_datetime('Lunes, 03 de Abril de 2017, 16:30:26', format)
      assert_equal 'Friday, 24 de March de 2017, 16:30:26', translate_datetime('Viernes, 24 de Marzo de 2017, 16:30:26', format)
      assert_equal 'Tuesday, 28 de March de 2017, 16:30:26', translate_datetime('Martes, 28 de Marzo de 2017, 16:30:26', format)
    end
  end

  def test_condition_for_spanish_datetime
    I18n.with_locale :es do
      assert_equal Time.zone.local(2017, 4, 3, 16, 30, 26), condition_value('Lun, 03 Abr 2017 16:30:26', :datetime_picker)
      assert_equal Time.zone.local(2017, 3, 24, 16, 30, 26), condition_value('Vie, 24 Mar 2017 16:30:26', :datetime_picker)
      assert_equal Time.zone.local(2017, 3, 28, 16, 30, 26), condition_value('Mar, 28 Mar 2017 16:30:26', :datetime_picker)
    end
  end

  def test_condition_for_english_datetime
    assert_equal Time.zone.local(2017, 4, 3, 16, 30, 26), condition_value('Mon, 03 Apr 2017 16:30:26', :datetime_picker)
    assert_equal Time.zone.local(2017, 3, 24, 16, 30, 26), condition_value('Fri, 24 Mar 2017 16:30:26', :datetime_picker)
    assert_equal Time.zone.local(2017, 3, 28, 16, 30, 26), condition_value('Tue, 28 Mar 2017 16:30:26', :datetime_picker)
  end

  def test_condition_for_english_datetime_without_time
    assert_equal Time.zone.local(2017, 4, 3, 0, 0, 0), condition_value('Mon, 03 Apr 2017', :datetime_picker)
    assert_equal Time.zone.local(2017, 3, 24, 0, 0, 0), condition_value('Fri, 24 Mar 2017', :datetime_picker)
    assert_equal Time.zone.local(2017, 3, 28, 0, 0, 0), condition_value('Tue, 28 Mar 2017', :datetime_picker)
  end

  def test_condition_for_default_datetime_without_time
    assert_equal Time.zone.local(2017, 4, 3, 0, 0, 0), condition_value('2017-04-03', :datetime)
    assert_equal Time.zone.local(2017, 3, 24, 0, 0, 0), condition_value('2017-03-24', :datetime)
    assert_equal Time.zone.local(2017, 3, 28, 0, 0, 0), condition_value('2017-03-28', :datetime)
  end

  def test_condition_for_english_datetime_without_seconds
    assert_equal Time.zone.local(2017, 4, 3, 16, 30), condition_value('Mon, 03 Apr 2017 16:30', :datetime_picker)
    assert_equal Time.zone.local(2017, 3, 24, 16, 30), condition_value('Fri, 24 Mar 2017 16:30', :datetime_picker)
    assert_equal Time.zone.local(2017, 3, 28, 16, 30), condition_value('Tue, 28 Mar 2017 16:30', :datetime_picker)
  end

  def test_condition_for_default_datetime_without_seconds
    assert_equal Time.zone.local(2017, 4, 3, 16, 30, 0), condition_value('2017-04-03 16:30', :datetime)
    assert_equal Time.zone.local(2017, 3, 24, 16, 30, 0), condition_value('2017-03-24 16:30', :datetime)
    assert_equal Time.zone.local(2017, 3, 28, 16, 30, 0), condition_value('2017-03-28 16:30', :datetime)
  end

  def test_condition_for_time
    assert_equal Time.current.change(hour: 16, min: 30), condition_value('16:30')
    assert_equal Time.current.change(hour: 16, min: 30, sec: 26), condition_value('16:30:26')
  end

  def test_condition_for_datetime_with_zone
    assert_equal ActiveSupport::TimeZone[3].local(2017, 4, 8, 16, 30, 0), condition_value('2017-04-08 16:30 +0300', :datetime)
  end

  def test_condition_for_spanish_date
    @config.columns[:run_at].options[:format] = :long
    I18n.with_locale :es do
      assert_equal Date.new(2017, 4, 3), condition_value('03 de Abril de 2017', :date_picker, :to_date)
      assert_equal Date.new(2017, 3, 24), condition_value('24 de Marzo de 2017', :date_picker, :to_date)
      assert_equal Date.new(2017, 3, 28), condition_value('28 de Marzo de 2017', :date_picker, :to_date)
    end
  end

  def test_condition_for_english_date
    @config.columns[:run_at].options[:format] = :long
    assert_equal Date.new(2017, 4, 3), condition_value('April 03, 2017', :date_picker, :to_date)
    assert_equal Date.new(2017, 3, 24), condition_value('March 24, 2017', :date_picker, :to_date)
    assert_equal Date.new(2017, 3, 28), condition_value('March 28, 2017', :date_picker, :to_date)
  end

  private

  def translate_datetime(value, format = nil)
    format ||= I18n.t('time.formats.picker')
    self.class.translate_days_and_months(value, format)
  end

  def condition_value(value, ui_name = nil, conversion = nil)
    old_ui = @config.columns[:run_at].search_ui
    @config.columns[:run_at].search_ui = ui_name if ui_name
    self.class.condition_value_for_datetime(@config.columns[:run_at], value, conversion || :to_time).tap do
      @config.columns[:run_at].search_ui = old_ui
    end
  end

  def params_hash?(value)
    value.is_a? Hash
  end
end
